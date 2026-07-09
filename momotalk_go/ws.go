package main

import (
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/gorilla/websocket"
)

var hub = newHub()

func wsEvent(event string, data interface{}) []byte {
	b, err := json.Marshal(map[string]interface{}{"event": event, "data": data})
	if err != nil {
		log.Printf("[WS] marshal error: %v", err)
		return nil
	}
	return b
}

func notifyFriendsStatus(userID string, online bool) {
	rows, err := db.Query("SELECT friend_id FROM contacts WHERE owner_id=?", userID)
	if err != nil {
		return
	}
	defer rows.Close()
	payload := wsEvent("user_status", map[string]interface{}{
		"userId": userID,
		"online": online,
	})
	for rows.Next() {
		var friendID string
		rows.Scan(&friendID)
		hub.sendToUser(friendID, payload)
	}
	if err := rows.Err(); err != nil {
		log.Printf("[WS] rows iteration error: %v", err)
	}
}

const (
	maxWSMessageSize    = 65536
	maxSessionsPerUser  = 10
	maxWSWriteRate      = 30
	wsWriteRateInterval = time.Second
	wsPongWait          = 60 * time.Second
	wsPingPeriod        = 30 * time.Second
	wsWriteWait         = 10 * time.Second
)
var upgrader = websocket.Upgrader{CheckOrigin: checkWebSocketOrigin}

func handleWebSocket(w http.ResponseWriter, r *http.Request) {
	upgrader.ReadBufferSize = 4096
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("[WS] upgrade error: %v", err)
		return
	}
	conn.SetReadLimit(maxWSMessageSize)
	conn.SetReadDeadline(time.Now().Add(wsPongWait))
	conn.SetPongHandler(func(string) error {
		conn.SetReadDeadline(time.Now().Add(wsPongWait))
		return nil
	})

	userIP := r.RemoteAddr
	if idx := strings.LastIndex(userIP, ":"); idx != -1 {
		userIP = userIP[:idx]
	}

	session := &SessionInfo{
		ID:         genID(),
		conn:       conn,
		send:       make(chan []byte, 256),
		Connected:  time.Now().UTC().Format(time.RFC3339),
		RemoteAddr: r.RemoteAddr,
	}

	go func() {
		defer func() {
			hub.unregister <- session
			conn.Close()
		}()
		for {
			conn.SetReadDeadline(time.Now().Add(60 * time.Second))
			_, msg, err := conn.ReadMessage()
			if err != nil {
				break
			}
			if len(msg) > maxWSMessageSize {
				continue
			}
			var data map[string]interface{}
			if err := json.Unmarshal(msg, &data); err != nil {
				continue
			}
			event, _ := data["event"].(string)
			eventdata, _ := data["data"].(map[string]interface{})
			if eventdata == nil {
				eventdata = map[string]interface{}{}
			}
			switch event {
			case "auth":
				tokenStr, _ := eventdata["token"].(string)
				device, _ := eventdata["device"].(string)
				if device == "" {
					device = "unknown"
				}
				token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
					return jwtSecret, nil
				})
				if err != nil || !token.Valid {
					conn.Close()
					return
				}
				claims, ok := token.Claims.(jwt.MapClaims)
				if !ok {
					conn.Close()
					return
				}
				userID, _ := claims["userId"].(string)
				if userID == "" {
					conn.Close()
					return
				}
				tokenVersion, _ := claims["tokenVersion"].(float64)
				if tokenVersion > 0 {
					var currentVersion int
					db.QueryRow("SELECT COALESCE(token_version,0) FROM users WHERE id=?", userID).Scan(&currentVersion)
					if int(tokenVersion) != currentVersion {
						select {
						case session.send <- wsEvent("error", map[string]string{"reason": "token revoked"}):
						default:
						}
						time.Sleep(100 * time.Millisecond)
						conn.Close()
						return
					}
				}

				if banned, until := isBanned(userID); banned {
					reason := "account is banned"
					if until != "" {
						reason += " until " + until
					}
					select {
				case session.send <- wsEvent("error", map[string]string{"reason": reason}):
				default:
				}
					time.Sleep(500 * time.Millisecond)
					conn.Close()
					return
				}

				session.UserID = userID
				session.Device = device
				existing := hub.getUserSessions(userID)
				if len(existing) >= maxSessionsPerUser {
					select {
					case session.send <- wsEvent("error", map[string]string{"reason": "too many sessions"}):
					default:
					}
					time.Sleep(100 * time.Millisecond)
					conn.Close()
					return
				}
				for _, es := range existing {
					if es.Device == device {
						es.Disconnect("session_replaced")
						break
					}
				}
				hub.register <- session

				now := time.Now().UTC().Format(time.RFC3339)
				dbExecLog("UPDATE users SET last_seen=? WHERE id=?", now, userID)

				func() {
					oRows, err := db.Query("SELECT id, payload FROM offline_messages WHERE receiver_id=? ORDER BY created_at ASC", userID)
					if err != nil {
						return
					}
					defer oRows.Close()
					for oRows.Next() {
						var payload string
						oRows.Scan(new(string), &payload)
						select {
						case session.send <- []byte(payload):
						default:
						}
					}
					if err := oRows.Err(); err != nil {
						log.Printf("[WS] rows iteration error: %v", err)
					}
					dbExecLog("DELETE FROM offline_messages WHERE receiver_id=?", userID)
				}()
				log.Printf("[WS] user online: %s device=%s", userID, device)

			case "typing":
				targetID, _ := eventdata["targetId"].(string)
				peer := getPeer(session.UserID)
				hub.sendToUser(targetID, wsEvent("typing", map[string]interface{}{
					"senderId": session.UserID, "senderName": peer.Name,
				}))

			case "read":
				convID, _ := eventdata["conversationId"].(string)
				if convID != "" {
					dbExecLog("UPDATE conversations SET unread_count=0 WHERE id=? AND user_id=?", convID, session.UserID)
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?", convID, session.UserID).Scan(&convType)
					if err == nil {
						receiptPayload := map[string]interface{}{
							"conversationId": convID,
							"readerId":       session.UserID,
							"readAt":         time.Now().UTC().Format(time.RFC3339),
						}
						if convType == "GROUP" {
							if rRows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID); err == nil {
								for rRows.Next() {
									var uid string
									rRows.Scan(&uid)
									if uid != session.UserID {
										hub.sendToUser(uid, wsEvent("read_receipt", receiptPayload))
									}
								}
								if err := rRows.Err(); err != nil {
									log.Printf("[WS] rows iteration error: %v", err)
								}
								rRows.Close()
							}
						} else {
							peerID := extractPeerID(convID, session.UserID)
							hub.sendToUser(peerID, wsEvent("read_receipt", receiptPayload))
						}
					}
				}

			case "message":
				clientMsgID, _ := eventdata["clientMsgId"].(string)
				convID, _ := eventdata["conversationId"].(string)
				content, _ := eventdata["content"].(string)
				if clientMsgID != "" && convID != "" && content != "" {
					if banned, _ := isBanned(session.UserID); banned {
						select {
						case session.send <- wsEvent("error", map[string]string{"reason": "banned"}):
						default:
						}
						continue
					}
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?",
						convID, session.UserID).Scan(&convType)
					if err == nil {
						msgID := genID()
						now := time.Now().UTC().Format(time.RFC3339)
						dbExecLog("INSERT INTO messages (id, conversation_id, sender_id, content, created_at) VALUES (?, ?, ?, ?, ?)",
							msgID, convID, session.UserID, content, now)

						updateConversation(convID, session.UserID, content, now, false)

						sender := getPeer(session.UserID)
						msgPayload := map[string]interface{}{
							"id": msgID, "conversationId": convID, "senderId": session.UserID,
							"content": content, "messageType": "TEXT", "meta": map[string]interface{}{},
							"createdAt": now, "sender": sender,
						}

						convUpdatedPayload := wsEvent("conversation_updated", map[string]interface{}{
							"conversationId": convID,
						})
						if convType == "GROUP" {
							if gRows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID); err == nil {
								for gRows.Next() {
									var uid string
									gRows.Scan(&uid)
									if uid != session.UserID {
										ensureConversation(uid, "GROUP", convID)
										updateConversation(convID, uid, content, now, true)
										hub.sendToUser(uid, wsEvent("new_message", msgPayload))
										hub.sendToUser(uid, convUpdatedPayload)
									}
								}
								if err := gRows.Err(); err != nil {
									log.Printf("[WS] rows iteration error: %v", err)
								}
								gRows.Close()
							}
						} else {
							peerID := extractPeerID(convID, session.UserID)
							ensureConversation(peerID, "PRIVATE", convID)
							updateConversation(convID, peerID, content, now, true)
							hub.sendToUser(peerID, wsEvent("new_message", msgPayload))
							hub.sendToUser(peerID, convUpdatedPayload)
							if !hub.userHasSession(peerID) {
								dbExecLog("INSERT INTO offline_messages (id, receiver_id, payload) VALUES (?, ?, ?)",
									genID(), peerID, mustJSON(wsEvent("new_message", msgPayload)))
							}
						}

						select {
						case session.send <- wsEvent("message_ack", map[string]interface{}{
							"clientMsgId": clientMsgID,
							"msgId":       msgID,
							"createdAt":   now,
						}):
						default:
						}

						// 通知发送者的其他设备（同账号多端同步）
						hub.mu.RLock()
						for _, s := range hub.sessions[session.UserID] {
							if s.ID == session.ID {
								continue
							}
							select {
							case s.send <- wsEvent("new_message", msgPayload):
							default:
							}
						}
						hub.mu.RUnlock()
					}
				}
			}
		}
	}()

	go func() {
		defer func() {
			if r := recover(); r != nil {
				log.Printf("WebSocket writer recovered: %v", r)
			}
		}()
		ticker := time.NewTicker(wsWriteRateInterval)
		defer ticker.Stop()
		writeBudget := maxWSWriteRate
		for msg := range session.send {
			if writeBudget <= 0 {
				<-ticker.C
				writeBudget = maxWSWriteRate
			}
			writeBudget--
			if err := conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				break
			}
		}
	}()

	go func() {
		ticker := time.NewTicker(wsPingPeriod)
		defer ticker.Stop()
		for range ticker.C {
			conn.SetWriteDeadline(time.Now().Add(wsWriteWait))
			if err := conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}()
}
