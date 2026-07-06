package main

import (
	"encoding/json"
	"log"
	"net/http"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/gorilla/websocket"
)

type WSClient struct {
	conn   *websocket.Conn
	userID string
	send   chan []byte
}

type WSHub struct {
	clients    map[string]*WSClient
	broadcast  chan []byte
	register   chan *WSClient
	unregister chan *WSClient
	mu         sync.RWMutex
}

var hub = &WSHub{
	clients:    make(map[string]*WSClient),
	broadcast:  make(chan []byte, 256),
	register:   make(chan *WSClient),
	unregister: make(chan *WSClient),
}

func (h *WSHub) run() {
	for {
		select {
		case client := <-h.register:
			h.mu.Lock()
			h.clients[client.userID] = client
			h.mu.Unlock()
			if client.userID != "" {
				notifyFriendsStatus(client.userID, true)
			}
			log.Printf("[WS] user online: %s", client.userID)
		case client := <-h.unregister:
			userID := client.userID
			h.mu.Lock()
			if _, ok := h.clients[userID]; ok {
				delete(h.clients, userID)
				close(client.send)
			}
			h.mu.Unlock()
			if userID != "" {
				notifyFriendsStatus(userID, false)
			}
		case message := <-h.broadcast:
			h.mu.RLock()
			clients := make([]*WSClient, 0, len(h.clients))
			for _, c := range h.clients {
				clients = append(clients, c)
			}
			h.mu.RUnlock()
			var dead []*WSClient
			for _, client := range clients {
				select {
				case client.send <- message:
				default:
					dead = append(dead, client)
				}
			}
			if len(dead) > 0 {
				h.mu.Lock()
				for _, client := range dead {
					if _, ok := h.clients[client.userID]; ok {
						delete(h.clients, client.userID)
						close(client.send)
					}
				}
				h.mu.Unlock()
			}
		}
	}
}

func (h *WSHub) sendToUser(userID string, payload []byte) {
	if payload == nil {
		return
	}
	h.mu.RLock()
	client, ok := h.clients[userID]
	h.mu.RUnlock()
	if !ok {
		return
	}
	select {
	case client.send <- payload:
	default:
	}
}

func (h *WSHub) broadcastAll(payload []byte) {
	if payload == nil {
		return
	}
	h.mu.RLock()
	clients := make([]*WSClient, 0, len(h.clients))
	for _, c := range h.clients {
		clients = append(clients, c)
	}
	h.mu.RUnlock()
	for _, client := range clients {
		select {
		case client.send <- payload:
		default:
		}
	}
}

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
}

var upgrader = websocket.Upgrader{CheckOrigin: checkWebSocketOrigin}

func handleWebSocket(w http.ResponseWriter, r *http.Request) {
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	client := &WSClient{conn: conn, send: make(chan []byte, 256)}
	go func() {
		defer func() {
			hub.unregister <- client
			conn.Close()
		}()
		for {
			_, msg, err := conn.ReadMessage()
			if err != nil {
				break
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
				token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
					return jwtSecret, nil
				})
				if err != nil || !token.Valid {
					conn.Close()
					return
				}
				claims := token.Claims.(jwt.MapClaims)
				userID, _ := claims["userId"].(string)
				client.userID = userID
				hub.register <- client

				now := time.Now().UTC().Format(time.RFC3339)
				dbExecLog("UPDATE users SET last_seen=? WHERE id=?", now, userID)

				rows, _ := db.Query("SELECT id, payload FROM offline_messages WHERE receiver_id=? ORDER BY created_at ASC", userID)
				if rows != nil {
					for rows.Next() {
						var id, payload string
						rows.Scan(&id, &payload)
						client.send <- []byte(payload)
					}
					rows.Close()
					dbExecLog("DELETE FROM offline_messages WHERE receiver_id=?", userID)
				}
				log.Printf("[WS] user online: %s", userID)

			case "typing":
				targetID, _ := eventdata["targetId"].(string)
				peer := getPeer(client.userID)
				hub.sendToUser(targetID, wsEvent("typing", map[string]interface{}{
					"senderId": client.userID, "senderName": peer.Name,
				}))

			case "read":
				convID, _ := eventdata["conversationId"].(string)
				if convID != "" {
					dbExecLog("UPDATE conversations SET unread_count=0 WHERE id=? AND user_id=?", convID, client.userID)
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?", convID, client.userID).Scan(&convType)
					if err == nil {
						receiptPayload := map[string]interface{}{
							"conversationId": convID,
							"readerId":       client.userID,
							"readAt":         time.Now().UTC().Format(time.RFC3339),
						}
						if convType == "GROUP" {
							rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID)
							if rows != nil {
								for rows.Next() {
									var uid string
									rows.Scan(&uid)
									if uid != client.userID {
										hub.sendToUser(uid, wsEvent("read_receipt", receiptPayload))
									}
								}
								rows.Close()
							}
						} else {
							peerID := extractPeerID(convID, client.userID)
							hub.sendToUser(peerID, wsEvent("read_receipt", receiptPayload))
						}
					}
				}

			case "message":
				clientMsgID, _ := eventdata["clientMsgId"].(string)
				convID, _ := eventdata["conversationId"].(string)
				content, _ := eventdata["content"].(string)
				if clientMsgID != "" && convID != "" && content != "" {
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?",
						convID, client.userID).Scan(&convType)
					if err == nil {
						msgID := genID()
						now := time.Now().UTC().Format(time.RFC3339)
						dbExecLog("INSERT INTO messages (id, conversation_id, sender_id, content) VALUES (?, ?, ?, ?)",
							msgID, convID, client.userID, content)

						updateConversation(convID, client.userID, content, now, false)

						sender := getPeer(client.userID)
						msgPayload := map[string]interface{}{
							"id": msgID, "conversationId": convID, "senderId": client.userID,
							"content": content, "messageType": "TEXT", "meta": map[string]interface{}{},
							"createdAt": now, "sender": sender,
						}

						if convType == "GROUP" {
							rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID)
							if rows != nil {
								for rows.Next() {
									var uid string
									rows.Scan(&uid)
									if uid != client.userID {
										ensureConversation(uid, "GROUP", convID)
										updateConversation(convID, uid, content, now, true)
										hub.sendToUser(uid, wsEvent("new_message", msgPayload))
									}
								}
								rows.Close()
							}
						} else {
							peerID := extractPeerID(convID, client.userID)
							ensureConversation(peerID, "PRIVATE", convID)
							updateConversation(convID, peerID, content, now, true)
							hub.sendToUser(peerID, wsEvent("new_message", msgPayload))
							if _, ok := hub.clients[peerID]; !ok {
								dbExecLog("INSERT INTO offline_messages (id, receiver_id, payload) VALUES (?, ?, ?)",
									genID(), peerID, mustJSON(wsEvent("new_message", msgPayload)))
							}
						}

						client.send <- wsEvent("message_ack", map[string]interface{}{
							"clientMsgId": clientMsgID,
							"msgId":       msgID,
							"createdAt":   now,
						})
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
		for msg := range client.send {
			if err := conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				break
			}
		}
	}()
}
