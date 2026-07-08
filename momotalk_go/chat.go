package main

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"time"
)

func handleGetConversations(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT id, type, COALESCE(last_msg_content,''), COALESCE(last_msg_time,''),
		unread_count, muted, pinned, archived, updated_at
		FROM conversations WHERE user_id=? ORDER BY pinned DESC, updated_at DESC`, userID)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, convType, lastMsg, lastMsgTime, updatedAt string
		var unread, muted, pinned, archived int
		if err := rows.Scan(&id, &convType, &lastMsg, &lastMsgTime, &unread, &muted, &pinned, &archived, &updatedAt); err != nil {
			log.Printf("[Chat] scan conversation row error: %v", err)
			continue
		}
		var peerID string
		if convType == "GROUP" {
			peerID = id
		} else {
			parts := strings.Split(id, "_")
			if len(parts) == 2 {
				if parts[0] == userID {
					peerID = parts[1]
				} else {
					peerID = parts[0]
				}
			}
		}
		peer := buildConversationPeer(userID, convType, peerID)
		var lm interface{}
		if lastMsg != "" {
			lm = map[string]string{"content": lastMsg, "createdAt": lastMsgTime}
		}
		result = append(result, map[string]interface{}{
			"id": id, "type": convType, "peer": peer,
			"lastMessage": lm, "unreadCount": unread, "updatedAt": updatedAt,
			"muted": muted == 1, "pinned": pinned == 1, "archived": archived == 1,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Chat] rows iteration error: %v", err)
	}
	// 检查 group_members 中是否有缺失的群组会话行（兼容旧数据）
	if gRows, err := db.Query(`SELECT group_id FROM group_members WHERE user_id=?`, userID); err == nil {
		for gRows.Next() {
			var gid string
			gRows.Scan(&gid)
			found := false
			for _, r := range result {
				if r["type"] == "GROUP" && r["id"] == gid {
					found = true
					break
				}
			}
			if !found {
				findOrCreateConversation(userID, "GROUP", gid)
				now := time.Now().UTC().Format(time.RFC3339)
				db.Exec("UPDATE conversations SET last_msg_content='', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, gid, userID)
				result = append(result, map[string]interface{}{
					"id": gid, "type": "GROUP",
					"peer": buildConversationPeer(userID, "GROUP", gid),
					"lastMessage": nil, "unreadCount": 0, "updatedAt": now,
					"muted": false, "pinned": false, "archived": false,
				})
			}
		}
		if err := gRows.Err(); err != nil {
			log.Printf("[Chat] group members iteration error: %v", err)
		}
		gRows.Close()
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleGetConversation(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	convID := strings.TrimPrefix(r.URL.Path, "/api/conversations/")

	var id, convType, lastMsg, lastMsgTime, updatedAt string
	var unread, muted, pinned, archived int
	err := db.QueryRow(`SELECT id, type, COALESCE(last_msg_content,''), COALESCE(last_msg_time,''),
		unread_count, muted, pinned, archived, updated_at
		FROM conversations WHERE id=? AND user_id=?`, convID, userID).
		Scan(&id, &convType, &lastMsg, &lastMsgTime, &unread, &muted, &pinned, &archived, &updatedAt)
	if err != nil {
		jsonError(w, 404, "CONVERSATION_NOT_FOUND", "conversation not found")
		return
	}

	var peerID string
	if convType == "GROUP" {
		peerID = id
	} else {
		parts := strings.Split(id, "_")
		if len(parts) == 2 {
			if parts[0] == userID {
				peerID = parts[1]
			} else {
				peerID = parts[0]
			}
		}
	}
	peer := buildConversationPeer(userID, convType, peerID)

	var lm interface{}
	if lastMsg != "" {
		lm = map[string]string{"content": lastMsg, "createdAt": lastMsgTime}
	}
	jsonResponse(w, 200, map[string]interface{}{
		"id": id, "type": convType, "peer": peer,
		"lastMessage": lm, "unreadCount": unread, "updatedAt": updatedAt,
		"muted": muted == 1, "pinned": pinned == 1, "archived": archived == 1,
	})
}

func handleUpdateConversation(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	convID := strings.TrimPrefix(r.URL.Path, "/api/conversations/")


	var req struct {
		Muted    *bool  `json:"muted"`
		Pinned   *bool  `json:"pinned"`
		Archived *bool  `json:"archived"`
		Unread   *int   `json:"unread"`
		LastRead *string `json:"lastReadMessageId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	sets := []string{}
	args := []interface{}{}
	if req.Muted != nil {
		sets = append(sets, "muted=?")
		args = append(args, boolToInt(*req.Muted))
	}
	if req.Pinned != nil {
		sets = append(sets, "pinned=?")
		args = append(args, boolToInt(*req.Pinned))
	}
	if req.Archived != nil {
		sets = append(sets, "archived=?")
		args = append(args, boolToInt(*req.Archived))
	}
	if req.Unread != nil {
		sets = append(sets, "unread_count=?")
		args = append(args, *req.Unread)
	}
	if req.LastRead != nil {
		sets = append(sets, "unread_count=0")
	}
	if len(sets) == 0 {
		jsonError(w, 400, "NO_CHANGES", "no fields to update")
		return
	}
	args = append(args, convID, userID)
	if _, err := db.Exec("UPDATE conversations SET "+strings.Join(sets, ", ")+" WHERE id=? AND user_id=?", args...); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update conversation")
		return
	}

	hub.sendToUser(userID, wsEvent("conversation_updated", map[string]interface{}{
		"conversationId": convID,
	}))

	jsonResponse(w, 200, nil)
}

func handleSendMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		ConversationID string      `json:"conversationId"`
		Content        string      `json:"content"`
		MessageType    string      `json:"messageType"`
		Meta           interface{} `json:"meta"`
		ReplyToID      string      `json:"replyToId"`
	}
	if err := decodeJSON(r, &req); err != nil || req.ConversationID == "" || req.Content == "" {
		jsonError(w, 400, "INVALID_PARAMS", "conversation ID and content required")
		return
	}
	if len(req.Content) > maxMessageLen {
		jsonError(w, 400, "CONTENT_TOO_LONG", "message too long (max 5000)")
		return
	}

	if req.MessageType == "" {
		req.MessageType = "TEXT"
	}

	var convType string
	err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?",
		req.ConversationID, userID).Scan(&convType)
	if err != nil {
		jsonError(w, 404, "CONVERSATION_NOT_FOUND", "conversation not found")
		return
	}

	metaJSON := "{}"
	if req.Meta != nil {
		if b, err := json.Marshal(req.Meta); err == nil {
			metaJSON = string(b)
		}
	}

	msgID := genID()
	now := time.Now().UTC().Format(time.RFC3339)
	if _, err := db.Exec("INSERT INTO messages (id, conversation_id, sender_id, content, message_type, meta, reply_to_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
		msgID, req.ConversationID, userID, req.Content, req.MessageType, metaJSON, nullStr(req.ReplyToID), now); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to save message")
		return
	}

	if convType == "GROUP" {
		dbExecLog("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=?, unread_count=unread_count+1 WHERE id=? AND user_id!=?",
			req.Content, now, now, req.ConversationID, userID)
		updateConversation(req.ConversationID, userID, req.Content, now, false)
	} else {
		updateConversation(req.ConversationID, userID, req.Content, now, false)
		peerID := extractPeerID(req.ConversationID, userID)
		ensureConversation(peerID, "PRIVATE", req.ConversationID)
		updateConversation(req.ConversationID, peerID, req.Content, now, true)
	}

	sender := getPeer(userID)
	var metaObj interface{}
	if req.Meta != nil {
		metaObj = req.Meta
	} else {
		metaObj = map[string]interface{}{}
	}
	msgPayload := map[string]interface{}{
		"id": msgID, "conversationId": req.ConversationID, "senderId": userID,
		"content": req.Content, "messageType": req.MessageType, "meta": metaObj,
		"replyToId": nullStr(req.ReplyToID), "createdAt": now, "sender": sender,
	}

	convUpdatedPayload := wsEvent("conversation_updated", map[string]interface{}{
		"conversationId": req.ConversationID,
	})
	if convType == "GROUP" {
		go func() {
			if gRows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", req.ConversationID); err == nil {
				for gRows.Next() {
					var uid string
					gRows.Scan(&uid)
					if uid != userID {
						hub.sendToUser(uid, wsEvent("new_message", msgPayload))
						hub.sendToUser(uid, convUpdatedPayload)
					}
				}
				if err := gRows.Err(); err != nil {
					log.Printf("[Chat] rows iteration error: %v", err)
				}
				gRows.Close()
			}
		}()
	} else {
		parts := strings.Split(req.ConversationID, "_")
		if len(parts) == 2 {
			var peerID string
			if parts[0] == userID {
				peerID = parts[1]
			} else {
				peerID = parts[0]
			}
			hub.sendToUser(peerID, wsEvent("new_message", msgPayload))
			hub.sendToUser(peerID, convUpdatedPayload)
			if !hub.userHasSession(peerID) {
				dbExecLog("INSERT INTO offline_messages (id, receiver_id, payload) VALUES (?, ?, ?)",
					genID(), peerID, mustJSON(wsEvent("new_message", msgPayload)))
			}
		}
	}

	log.Printf("[Message] send: user=%s conv=%s msgId=%s", userID, req.ConversationID, msgID)
	jsonResponse(w, 200, map[string]interface{}{"msgId": msgID})
}

func handleGetMessages(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	convID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	convID = strings.Split(convID, "?")[0]

	var member bool
	db.QueryRow("SELECT COUNT(*) FROM conversations WHERE id=? AND user_id=?", convID, userID).Scan(&member)
	if !member {
		jsonError(w, 403, "FORBIDDEN", "not a participant in this conversation")
		return
	}

	limit := 30
	if l := r.URL.Query().Get("limit"); l != "" {
		fmt.Sscanf(l, "%d", &limit)
	}
	lastID := r.URL.Query().Get("lastId")

	query := `SELECT m.id, m.conversation_id, m.sender_id, m.content, COALESCE(m.message_type,'TEXT'),
		COALESCE(m.meta,'{}'), COALESCE(m.reply_to_id,''), COALESCE(m.edited_at,''),
		COALESCE(m.deleted_at,''), m.created_at,
		u.id, u.name, COALESCE(u.avatar,'')
		FROM messages m JOIN users u ON m.sender_id = u.id
		WHERE m.conversation_id = ? AND m.deleted_at IS NULL`
	args := []interface{}{convID}

	if lastID != "" {
		var cursorTime string
		if err := db.QueryRow("SELECT created_at FROM messages WHERE id=?", lastID).Scan(&cursorTime); err == nil && cursorTime != "" {
			query += " AND (m.created_at < ? OR (m.created_at = ? AND m.id < ?))"
			args = append(args, cursorTime, cursorTime, lastID)
		}
	}
	query += " ORDER BY m.created_at DESC LIMIT ?"
	args = append(args, limit)

	rows, err := db.Query(query, args...)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()

	var msgs []map[string]interface{}
	for rows.Next() {
		var id, cID, senderID, content, messageType, metaStr, replyTo, editedAt, deletedAt, createdAt string
		var sID, sName, sAvatar string
		rows.Scan(&id, &cID, &senderID, &content, &messageType, &metaStr, &replyTo, &editedAt, &deletedAt, &createdAt, &sID, &sName, &sAvatar)
		var meta interface{}
		json.Unmarshal([]byte(metaStr), &meta)
		if meta == nil {
			meta = map[string]interface{}{}
		}
		msgs = append(msgs, map[string]interface{}{
			"id": id, "conversationId": cID, "senderId": senderID,
			"content": content, "messageType": messageType, "meta": meta,
			"replyToId": nullStr(replyTo), "editedAt": nullStr(editedAt),
			"deletedAt": nullStr(deletedAt), "createdAt": createdAt,
			"sender": map[string]string{"id": sID, "name": sName, "avatar": sAvatar},
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Chat] rows iteration error: %v", err)
	}
	for i, j := 0, len(msgs)-1; i < j; i, j = i+1, j-1 {
		msgs[i], msgs[j] = msgs[j], msgs[i]
	}
	if msgs == nil {
		msgs = []map[string]interface{}{}
	}
	jsonResponse(w, 200, msgs)
}

func broadcastToConversation(convID, event string, payload map[string]interface{}) {
	go func() {
		var convType string
		err := db.QueryRow("SELECT type FROM conversations WHERE id=? LIMIT 1", convID).Scan(&convType)
		if err != nil {
			return
		}
		if convType == "GROUP" {
			if bRows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID); err == nil {
				for bRows.Next() {
					var uid string
					bRows.Scan(&uid)
					hub.sendToUser(uid, wsEvent(event, payload))
				}
				if err := bRows.Err(); err != nil {
					log.Printf("[Chat] rows iteration error: %v", err)
				}
				bRows.Close()
			}
		} else {
			if bRows, err := db.Query("SELECT user_id FROM conversations WHERE id=?", convID); err == nil {
				for bRows.Next() {
					var uid string
					bRows.Scan(&uid)
					hub.sendToUser(uid, wsEvent(event, payload))
				}
				if err := bRows.Err(); err != nil {
					log.Printf("[Chat] rows iteration error: %v", err)
				}
				bRows.Close()
			}
		}
	}()
}

func handleEditMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	path := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	path = strings.TrimSuffix(path, "/edit")
	msgID := path
	var req struct {
		Content string `json:"content"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Content == "" {
		jsonError(w, 400, "INVALID_PARAMS", "content required")
		return
	}
	var senderID, convID string
	err := db.QueryRow("SELECT sender_id, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "can only edit your own messages")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	log.Printf("[Message] edit: user=%s msg=%s", userID, msgID)
	dbExecLog("UPDATE messages SET content=?, edited_at=? WHERE id=?", req.Content, now, msgID)
	broadcastToConversation(convID, "message_edited", map[string]interface{}{
		"msgId":    msgID,
		"content":  req.Content,
		"editedAt": now,
	})
	jsonResponse(w, 200, nil)
}

func handleDeleteMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	msgID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	var senderID, convID string
	err := db.QueryRow("SELECT sender_id, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "can only delete your own messages")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	log.Printf("[Message] delete: user=%s msg=%s", userID, msgID)
	dbExecLog("UPDATE messages SET deleted_at=? WHERE id=?", now, msgID)
	broadcastToConversation(convID, "message_deleted", map[string]interface{}{
		"msgId":     msgID,
		"deletedAt": now,
	})
	jsonResponse(w, 200, nil)
}

func handleRevokeMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	msgID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	msgID = strings.TrimSuffix(msgID, "/revoke")
	var senderID, createdAt, convID string
	err := db.QueryRow("SELECT sender_id, created_at, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &createdAt, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "can only revoke your own messages")
		return
	}
	t, err2 := time.Parse(time.RFC3339, createdAt)
	if err2 != nil {
		t, err2 = time.Parse("2006-01-02 15:04:05", createdAt)
	}
	if err2 != nil || time.Since(t) > 30*time.Minute {
		jsonError(w, 400, "REVOKE_TIMEOUT", "revoke time limit exceeded (30 min)")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	sender := getPeer(userID)
	log.Printf("[Message] revoke: user=%s msg=%s", userID, msgID)
	dbExecLog("DELETE FROM messages WHERE id=?", msgID)
	broadcastToConversation(convID, "message_revoked", map[string]interface{}{
		"msgId":      msgID,
		"senderId":   userID,
		"senderName": sender.Name,
		"revokedAt":  now,
	})
	jsonResponse(w, 200, nil)
}
