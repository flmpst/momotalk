package main

import (
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

type SessionInfo struct {
	ID         string            `json:"id"`
	UserID     string            `json:"userId"`
	Device     string            `json:"device"`
	Connected  string            `json:"connected"`
	RemoteAddr string            `json:"remoteAddr,omitempty"`
	conn       *websocket.Conn
	send       chan []byte
}

type WSHub struct {
	sessions   map[string][]*SessionInfo
	broadcast  chan []byte
	register   chan *SessionInfo
	unregister chan *SessionInfo
	mu         sync.RWMutex
}

func newHub() *WSHub {
	return &WSHub{
		sessions:   make(map[string][]*SessionInfo),
		broadcast:  make(chan []byte, 256),
		register:   make(chan *SessionInfo),
		unregister: make(chan *SessionInfo),
	}
}

func (h *WSHub) run() {
	for {
		select {
		case s := <-h.register:
			h.mu.Lock()
			existing := h.sessions[s.UserID]
			var updated []*SessionInfo
			for _, es := range existing {
				if es.Device == s.Device {
					es.disconnectLocked()
					continue
				}
				updated = append(updated, es)
			}
			updated = append(updated, s)
			h.sessions[s.UserID] = updated
			wasOffline := len(existing) == 0
			h.mu.Unlock()

			if wasOffline && s.UserID != "" {
				notifyFriendsStatus(s.UserID, true)
			}
			log.Printf("[WS] user online: %s device=%s", s.UserID, s.Device)

		case s := <-h.unregister:
			h.mu.Lock()
			existing := h.sessions[s.UserID]
			var updated []*SessionInfo
			for _, es := range existing {
				if es.ID == s.ID {
					closeSend(es.send)
					continue
				}
				updated = append(updated, es)
			}
			if len(updated) == 0 {
				delete(h.sessions, s.UserID)
			} else {
				h.sessions[s.UserID] = updated
			}
			wentOffline := len(existing) == 1 && existing[0].ID == s.ID
			h.mu.Unlock()

			if wentOffline && s.UserID != "" {
				notifyFriendsStatus(s.UserID, false)
			}

		case message := <-h.broadcast:
			h.mu.RLock()
			var allSessions []*SessionInfo
			for _, sl := range h.sessions {
				allSessions = append(allSessions, sl...)
			}
			h.mu.RUnlock()
			var dead []*SessionInfo
			for _, s := range allSessions {
				select {
				case s.send <- message:
				default:
					dead = append(dead, s)
				}
			}
			if len(dead) > 0 {
				h.mu.Lock()
				for _, s := range dead {
					sl := h.sessions[s.UserID]
					var updated []*SessionInfo
					for _, es := range sl {
						if es.ID == s.ID {
							closeSend(es.send)
							continue
						}
						updated = append(updated, es)
					}
					if len(updated) == 0 {
						delete(h.sessions, s.UserID)
					} else {
						h.sessions[s.UserID] = updated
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
	defer h.mu.RUnlock()
	for _, s := range h.sessions[userID] {
		select {
		case s.send <- payload:
		default:
		}
	}
}

func (h *WSHub) broadcastAll(payload []byte) {
	if payload == nil {
		return
	}
	h.mu.RLock()
	defer h.mu.RUnlock()
	for _, sl := range h.sessions {
		for _, s := range sl {
			select {
			case s.send <- payload:
			default:
			}
		}
	}
}

func (h *WSHub) userHasSession(userID string) bool {
	h.mu.RLock()
	sl := h.sessions[userID]
	has := len(sl) > 0
	h.mu.RUnlock()
	return has
}

func (h *WSHub) getUserSessions(userID string) []*SessionInfo {
	h.mu.RLock()
	sl := h.sessions[userID]
	result := make([]*SessionInfo, len(sl))
	copy(result, sl)
	h.mu.RUnlock()
	return result
}

func (s *SessionInfo) disconnectLocked() {
	payload, _ := json.Marshal(map[string]interface{}{
		"event": "disconnect",
		"data":  map[string]string{"reason": "session_replaced"},
	})
	select {
	case s.send <- payload:
	default:
	}
	closeSend(s.send)
	s.conn.Close()
}

func (s *SessionInfo) Disconnect(reason string) {
	payload, _ := json.Marshal(map[string]interface{}{
		"event": "disconnect",
		"data":  map[string]string{"reason": reason},
	})
	select {
	case s.send <- payload:
		time.Sleep(100 * time.Millisecond)
	default:
	}

	hub.mu.Lock()
	sl := hub.sessions[s.UserID]
	var updated []*SessionInfo
	for _, es := range sl {
		if es.ID == s.ID {
			continue
		}
		updated = append(updated, es)
	}
	if len(updated) == 0 {
		delete(hub.sessions, s.UserID)
	} else {
		hub.sessions[s.UserID] = updated
	}
	hub.mu.Unlock()

	closeSend(s.send)
	s.conn.Close()
}

func (h *WSHub) kickSession(sessionID string) bool {
	h.mu.Lock()
	var target *SessionInfo
	var targetUserID string
	for userID, sl := range h.sessions {
		var updated []*SessionInfo
		for _, s := range sl {
			if s.ID == sessionID {
				target = s
				targetUserID = userID
				continue
			}
			updated = append(updated, s)
		}
		if target != nil {
			if len(updated) == 0 {
				delete(h.sessions, targetUserID)
			} else {
				h.sessions[targetUserID] = updated
			}
			break
		}
	}
	h.mu.Unlock()
	if target != nil {
		dbExecLog("UPDATE users SET token_version = COALESCE(token_version,0) + 1 WHERE id=?", targetUserID)
		target.disconnectLocked()
		return true
	}
	return false
}

func closeSend(ch chan []byte) {
	defer func() { recover() }()
	close(ch)
}

func (h *WSHub) closeAll() {
	h.mu.Lock()
	sessions := h.sessions
	h.sessions = make(map[string][]*SessionInfo)
	h.mu.Unlock()
	for _, sl := range sessions {
		for _, s := range sl {
			s.Disconnect("server_restart")
		}
	}
	time.Sleep(200 * time.Millisecond)
}

func isBanned(userID string) (bool, string) {
	var banned int
	var bannedUntil string
	err := db.QueryRow("SELECT COALESCE(banned,0), COALESCE(banned_until,'') FROM users WHERE id=?", userID).Scan(&banned, &bannedUntil)
	if err != nil {
		return false, ""
	}
	if banned == 0 {
		return false, ""
	}
	if bannedUntil != "" {
		t, parseErr := time.Parse(time.RFC3339, bannedUntil)
		if parseErr == nil && time.Now().UTC().After(t) {
			db.Exec("UPDATE users SET banned=0, banned_until=NULL WHERE id=?", userID)
			return false, ""
		}
	}
	return true, bannedUntil
}

func handleSessionsList(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	sessions := hub.getUserSessions(userID)
	result := make([]map[string]interface{}, 0, len(sessions))
	for _, s := range sessions {
		result = append(result, map[string]interface{}{
			"id":         s.ID,
			"device":     s.Device,
			"connected":  s.Connected,
			"remoteAddr": s.RemoteAddr,
		})
	}
	jsonResponse(w, 200, result)
}

func handleSessionsKick(w http.ResponseWriter, r *http.Request) {
	if r.Method != "DELETE" {
		jsonError(w, 405, "METHOD_NOT_ALLOWED", "use DELETE")
		return
	}
	userID := getUserID(r)
	sessionID := strings.TrimPrefix(r.URL.Path, "/api/sessions/")
	sessions := hub.getUserSessions(userID)
	found := false
	for _, s := range sessions {
		if s.ID == sessionID {
			found = true
			break
		}
	}
	if !found {
		jsonError(w, 404, "SESSION_NOT_FOUND", "session not found")
		return
	}
	if hub.kickSession(sessionID) {
		log.Printf("[Session] kicked: %s by %s", sessionID, userID)
		jsonResponse(w, 200, map[string]bool{"kicked": true})
	} else {
		jsonError(w, 404, "SESSION_NOT_FOUND", "session not found")
	}
}
