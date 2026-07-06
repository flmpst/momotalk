package main

import (
	crand "crypto/rand"
	"encoding/hex"
	"encoding/json"
	"log"
	"math/rand/v2"
	"net/http"
	"strings"
)

func genID() string {
	b := make([]byte, 16)
	if _, err := crand.Read(b); err != nil {
		log.Fatalf("[Util] failed to generate ID: %v", err)
	}
	return hex.EncodeToString(b)
}

func genFriendCode() string {
	const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	b := make([]byte, 6)
	for i := range b {
		b[i] = chars[rand.IntN(len(chars))]
	}
	return string(b)
}

func genGroupCode() string {
	const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	b := make([]byte, 6)
	for i := range b {
		b[i] = chars[rand.IntN(len(chars))]
	}
	return "GROUP-" + string(b)
}

func jsonResponse(w http.ResponseWriter, status int, data interface{}) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(APIResponse{Success: true, Data: data})
}

func jsonError(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(APIResponse{Success: false, Error: &ErrorBody{Code: code, Message: msg}})
}

func dbExecLog(query string, args ...interface{}) {
	_, err := db.Exec(query, args...)
	if err != nil {
		log.Printf("[DB] exec error: %v | query: %s", err, query)
	}
}

func decodeJSON(r *http.Request, v interface{}) error {
	return json.NewDecoder(r.Body).Decode(v)
}

func nullStr(s string) interface{} {
	if s == "" {
		return nil
	}
	return s
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func extractPeerID(convID, userID string) string {
	parts := strings.Split(convID, "_")
	if len(parts) == 2 {
		if parts[0] == userID {
			return parts[1]
		}
		return parts[0]
	}
	return convID
}

func updateConversation(convID, userID, content, now string, incrUnread bool) {
	if incrUnread {
		dbExecLog("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=?, unread_count=unread_count+1 WHERE id=? AND user_id=?",
			content, now, now, convID, userID)
	} else {
		dbExecLog("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=? WHERE id=? AND user_id=?",
			content, now, now, convID, userID)
	}
}

func ensureConversation(userID, convType, convID string) {
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM conversations WHERE id=? AND user_id=?", convID, userID).Scan(&cnt)
	if cnt == 0 {
		dbExecLog("INSERT INTO conversations (id, type, user_id) VALUES (?, ?, ?)", convID, convType, userID)
	}
}

func getPeer(userID string) *Peer {
	var p Peer
	if err := db.QueryRow("SELECT id, name, COALESCE(avatar,'') FROM users WHERE id=?", userID).
		Scan(&p.ID, &p.Name, &p.Avatar); err != nil {
		p.ID = userID
		p.Name = "Unknown"
	}
	return &p
}

func genConversationID(id1, id2 string) string {
	if id1 < id2 {
		return id1 + "_" + id2
	}
	return id2 + "_" + id1
}

func findOrCreateConversation(userID, convType, peerID string) string {
	var convID string
	if convType == "GROUP" {
		convID = peerID
	} else {
		convID = genConversationID(userID, peerID)
	}
	err := db.QueryRow("SELECT id FROM conversations WHERE id=? AND user_id=?", convID, userID).Scan(&convID)
	if err == nil {
		return convID
	}
	convID2 := convID
	db.Exec("INSERT INTO conversations (id, type, user_id) VALUES (?, ?, ?)",
		convID2, convType, userID)
	return convID2
}

func buildConversationPeer(userID, convType, peerID string) *Peer {
	if convType == "GROUP" && peerID != "" {
		var name, avatar string
		db.QueryRow("SELECT name, COALESCE(avatar,'') FROM groups_table WHERE id=?", peerID).Scan(&name, &avatar)
		return &Peer{ID: peerID, Name: name, Avatar: avatar}
	}
	if peerID != "" {
		return getPeer(peerID)
	}
	return nil
}

func mustJSON(v interface{}) string {
	b, err := json.Marshal(v)
	if err != nil {
		log.Printf("[JSON] mustJSON error: %v", err)
		return "{}"
	}
	return string(b)
}

func getUserID(r *http.Request) string {
	if v := r.Context().Value(userKey); v != nil {
		return v.(string)
	}
	return ""
}


