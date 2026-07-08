package main

import (
	"log"
	"net/http"
	"strings"
)

func handleAddFriend(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		FriendCode string `json:"friendCode"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	var target User
	err := db.QueryRow("SELECT id, name FROM users WHERE friend_code=?", req.FriendCode).Scan(&target.ID, &target.Name)
	if err != nil || target.ID == userID {
		jsonError(w, 404, "INVALID_CODE", "invalid friend code")
		return
	}
	dbExecLog("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), userID, target.ID)
	findOrCreateConversation(userID, "PRIVATE", target.ID)
	findOrCreateConversation(target.ID, "PRIVATE", userID)
	log.Printf("[Social] add friend: %s -> %s", userID, target.ID)
	jsonResponse(w, 200, map[string]interface{}{"friend": map[string]string{"name": target.Name, "id": target.ID}})
}

func handleFriendList(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,''), u.friend_code
		FROM contacts c JOIN users u ON c.friend_id = u.id WHERE c.owner_id = ?`, userID)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to query friends")
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, name, avatar, bio, fc string
		rows.Scan(&id, &name, &avatar, &bio, &fc)
		convID := findOrCreateConversation(userID, "PRIVATE", id)
		result = append(result, map[string]interface{}{
			"userId": id, "userName": name, "avatar": avatar,
			"bio": bio, "friendCode": fc, "conversationId": convID,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Social] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleFollow(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		FollowingID string `json:"followingId"`
	}
	if err := decodeJSON(r, &req); err != nil || req.FollowingID == "" || req.FollowingID == userID {
		jsonError(w, 400, "INVALID_PARAMS", "invalid parameters")
		return
	}
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM users WHERE id=?", req.FollowingID).Scan(&cnt)
	if cnt == 0 {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	db.QueryRow("SELECT COUNT(*) FROM follows WHERE follower_id=? AND following_id=?", userID, req.FollowingID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "ALREADY_FOLLOWING", "already following")
		return
	}
	log.Printf("[Social] follow: %s -> %s", userID, req.FollowingID)
	dbExecLog("INSERT INTO follows (follower_id, following_id) VALUES (?, ?)", userID, req.FollowingID)
	jsonResponse(w, 200, nil)
}

func handleUnfollow(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	followingID := strings.TrimPrefix(r.URL.Path, "/api/follow/")
	dbExecLog("DELETE FROM follows WHERE follower_id=? AND following_id=?", userID, followingID)
	jsonResponse(w, 200, nil)
}

func handleGetFollowing(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,'')
		FROM follows f JOIN users u ON f.following_id = u.id WHERE f.follower_id = ?`, userID)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, name, avatar, bio string
		rows.Scan(&id, &name, &avatar, &bio)
		result = append(result, map[string]interface{}{"userId": id, "userName": name, "avatar": avatar, "bio": bio})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Social] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleFriendRequestAdd(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		FriendCode string `json:"friendCode"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	var target User
	err := db.QueryRow("SELECT id, name FROM users WHERE friend_code=?", req.FriendCode).Scan(&target.ID, &target.Name)
	if err != nil || target.ID == userID {
		jsonError(w, 404, "INVALID_CODE", "invalid friend code")
		return
	}
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM contacts WHERE owner_id=? AND friend_id=?", userID, target.ID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "ALREADY_FRIENDS", "already friends")
		return
	}
	db.QueryRow("SELECT COUNT(*) FROM friend_requests WHERE from_user_id=? AND to_user_id=? AND status='pending'",
		userID, target.ID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "REQUEST_PENDING", "request already sent")
		return
	}
	log.Printf("[Social] friend request: %s -> %s", userID, target.ID)
	dbExecLog("INSERT INTO friend_requests (id, from_user_id, to_user_id) VALUES (?, ?, ?)", genID(), userID, target.ID)
	peer := getPeer(userID)
	hub.sendToUser(target.ID, wsEvent("friend_request", map[string]interface{}{"from": peer}))
	jsonResponse(w, 200, nil)
}

func handleFriendRequestAccept(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		RequestID string `json:"requestId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	var fromID, status string
	err := db.QueryRow("SELECT from_user_id, status FROM friend_requests WHERE id=? AND to_user_id=?",
		req.RequestID, userID).Scan(&fromID, &status)
	if err != nil || status != "pending" {
		jsonError(w, 404, "REQUEST_NOT_FOUND", "request not found or already processed")
		return
	}
	log.Printf("[Social] accept friend request: %s accepted %s", userID, fromID)

	tx, err := db.Begin()
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "database error")
		return
	}
	defer tx.Rollback()

	if _, err := tx.Exec("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), userID, fromID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to add contact")
		return
	}
	if _, err := tx.Exec("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), fromID, userID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to add reverse contact")
		return
	}
	if _, err := tx.Exec("UPDATE friend_requests SET status='accepted' WHERE id=?", req.RequestID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update friend request")
		return
	}
	if err := tx.Commit(); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to commit friend accept")
		return
	}

	findOrCreateConversation(userID, "PRIVATE", fromID)
	findOrCreateConversation(fromID, "PRIVATE", userID)
	peer := getPeer(userID)
	evt := wsEvent("friend_accepted", map[string]interface{}{"byUserId": userID, "byUserName": peer.Name})
	hub.sendToUser(fromID, evt)
	hub.sendToUser(userID, evt)
	jsonResponse(w, 200, nil)
}

func handleFriendRequestReject(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		RequestID string `json:"requestId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	dbExecLog("UPDATE friend_requests SET status='rejected' WHERE id=? AND to_user_id=?", req.RequestID, userID)
	jsonResponse(w, 200, nil)
}

func handleFriendRequestList(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT fr.id, fr.from_user_id, u.name, COALESCE(u.avatar,''), fr.created_at
		FROM friend_requests fr JOIN users u ON fr.from_user_id = u.id
		WHERE fr.to_user_id = ? AND fr.status = 'pending' ORDER BY fr.created_at DESC`, userID)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, fromID, name, avatar, createdAt string
		rows.Scan(&id, &fromID, &name, &avatar, &createdAt)
		result = append(result, map[string]interface{}{
			"id": id, "fromUserId": fromID, "fromUserName": name, "avatar": avatar, "createdAt": createdAt,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Social] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}
