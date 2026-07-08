package main

import (
	"log"
	"net/http"
	"strings"
	"time"
)

func handleCreateGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		Name      string   `json:"name"`
		Avatar    string   `json:"avatar"`
		MemberIDs []string `json:"memberIds"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	log.Printf("[Group] create: %s by %s", req.Name, userID)
	if req.Name == "" {
		req.Name = "New Group"
	}
	if len(req.Name) > maxNameLen {
		jsonError(w, 400, "INVALID_NAME", "group name too long (max 32)")
		return
	}
	groupID := genID()
	groupCode := genGroupCode()
	tx, err := db.Begin()
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to start transaction")
		return
	}
	defer tx.Rollback()
	if _, err = tx.Exec("INSERT INTO groups_table (id, name, group_code, avatar) VALUES (?, ?, ?, ?)",
		groupID, req.Name, groupCode, req.Avatar); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to create group")
		return
	}
	if _, err = tx.Exec("INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, 'OWNER')", groupID, userID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to add owner")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	convID := findOrCreateConversation(userID, "GROUP", groupID)
	if _, err = tx.Exec("UPDATE conversations SET last_msg_content='Group created', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, convID, userID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update conversation")
		return
	}
	for _, mid := range req.MemberIDs {
		if mid == userID {
			continue
		}
		if _, err = tx.Exec("INSERT OR IGNORE INTO group_members (group_id, user_id, role) VALUES (?, ?, 'MEMBER')", groupID, mid); err != nil {
			jsonError(w, 500, "INTERNAL_ERROR", "failed to add member")
			return
		}
		mConvID := findOrCreateConversation(mid, "GROUP", groupID)
		if _, err = tx.Exec("UPDATE conversations SET last_msg_content='You joined the group', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, mConvID, mid); err != nil {
			jsonError(w, 500, "INTERNAL_ERROR", "failed to update member conversation")
			return
		}
	}
	if err = tx.Commit(); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to commit transaction")
		return
	}
	jsonResponse(w, 200, map[string]interface{}{
		"id": groupID, "name": req.Name, "groupCode": groupCode, "avatar": req.Avatar,
	})
}

func handleJoinGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupCode string `json:"groupCode"`
	}
	if err := decodeJSON(r, &req); err != nil || req.GroupCode == "" {
		jsonError(w, 400, "INVALID_PARAMS", "group code required")
		return
	}
	var groupID, groupName string
	err := db.QueryRow("SELECT id, name FROM groups_table WHERE group_code=?", strings.ToUpper(req.GroupCode)).Scan(&groupID, &groupName)
	if err != nil {
		jsonError(w, 404, "GROUP_NOT_FOUND", "group not found")
		return
	}
	log.Printf("[Group] join: user=%s group=%s", userID, groupID)
	_, err = db.Exec("INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, 'MEMBER')", groupID, userID)
	if err != nil {
		jsonError(w, 409, "ALREADY_MEMBER", "already a member")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	convID := findOrCreateConversation(userID, "GROUP", groupID)
	db.Exec("UPDATE conversations SET last_msg_content='You joined the group', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, convID, userID)
	jsonResponse(w, 200, map[string]interface{}{"groupName": groupName, "groupId": groupID})
}

func handleLeaveGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupID string `json:"groupId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	dbExecLog("DELETE FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, userID)
	dbExecLog("DELETE FROM conversations WHERE id=? AND user_id=?", req.GroupID, userID)
	jsonResponse(w, 200, nil)
}

func handleDestroyGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	groupID := strings.TrimPrefix(r.URL.Path, "/api/groups/")
	log.Printf("[Group] destroy: %s by %s", groupID, userID)
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role)
	if err != nil || role != "OWNER" {
		jsonError(w, 403, "NOT_OWNER", "only the owner can destroy the group")
		return
	}
	tx, err := db.Begin()
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to start transaction")
		return
	}
	defer tx.Rollback()
	if _, err = tx.Exec("DELETE FROM conversations WHERE id=?", groupID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to delete conversations")
		return
	}
	if _, err = tx.Exec("DELETE FROM messages WHERE conversation_id=?", groupID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to delete messages")
		return
	}
	if _, err = tx.Exec("DELETE FROM group_members WHERE group_id=?", groupID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to delete members")
		return
	}
	if _, err = tx.Exec("DELETE FROM groups_table WHERE id=?", groupID); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to delete group")
		return
	}
	if err = tx.Commit(); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to commit transaction")
		return
	}
	hub.broadcastAll(wsEvent("group_destroyed", map[string]interface{}{"groupId": groupID}))
	jsonResponse(w, 200, nil)
}

func handleKickMember(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupID      string `json:"groupId"`
		TargetUserID string `json:"targetUserId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, userID).Scan(&role)
	if err != nil || (role != "OWNER" && role != "ADMIN") {
		jsonError(w, 403, "NOT_ADMIN", "insufficient permissions")
		return
	}
	log.Printf("[Group] kick: target=%s from group=%s by %s", req.TargetUserID, req.GroupID, userID)
	dbExecLog("DELETE FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, req.TargetUserID)
	dbExecLog("DELETE FROM conversations WHERE id=? AND user_id=?", req.GroupID, req.TargetUserID)
	hub.sendToUser(req.TargetUserID, wsEvent("conversation_updated", map[string]interface{}{
		"conversationId": req.GroupID,
	}))
	jsonResponse(w, 200, nil)
}

func handleGetGroupInfo(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	groupID := strings.TrimPrefix(r.URL.Path, "/api/groups/")
	groupID = strings.Split(groupID, "?")[0]
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role)
	if err != nil {
		jsonError(w, 403, "NOT_GROUP_MEMBER", "not a group member")
		return
	}
	var group Group
	err = db.QueryRow("SELECT id, name, group_code, COALESCE(announcement,''), created_at FROM groups_table WHERE id=?", groupID).
		Scan(&group.ID, &group.Name, &group.GroupCode, &group.Announcement, &group.CreatedAt)
	if err != nil {
		jsonError(w, 404, "GROUP_NOT_FOUND", "group does not exist")
		return
	}
	jsonResponse(w, 200, map[string]interface{}{
		"id": group.ID, "name": group.Name, "groupCode": group.GroupCode,
		"announcement": group.Announcement, "createdAt": group.CreatedAt, "role": role,
	})
}

func handleGetGroupMembers(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	groupID := strings.TrimPrefix(r.URL.Path, "/api/groups/")
	groupID = strings.TrimSuffix(groupID, "/members")
	var cnt int
	if err := db.QueryRow("SELECT COUNT(*) FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&cnt); err != nil || cnt == 0 {
		jsonError(w, 403, "NOT_GROUP_MEMBER", "not a group member")
		return
	}
	rows, err := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,''), gm.role
		FROM group_members gm JOIN users u ON gm.user_id = u.id WHERE gm.group_id = ?`, groupID)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, name, avatar, bio, role string
		rows.Scan(&id, &name, &avatar, &bio, &role)
		result = append(result, map[string]interface{}{
			"userId": id, "userName": name, "avatar": avatar, "bio": bio, "role": role,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Group] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleChangeMemberRole(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/groups/"), "/")
	groupID := parts[0]
	var role string
	if err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role); err != nil || role != "OWNER" {
		jsonError(w, 403, "NOT_OWNER", "only the owner can change member roles")
		return
	}
	var req struct {
		TargetUserID string `json:"targetUserId"`
		Role         string `json:"role"`
	}
	if err := decodeJSON(r, &req); err != nil || (req.Role != "ADMIN" && req.Role != "MEMBER") {
		jsonError(w, 400, "INVALID_PARAMS", "role must be ADMIN or MEMBER")
		return
	}
	if req.TargetUserID == userID {
		jsonError(w, 400, "SELF_ROLE", "cannot change your own role")
		return
	}
	result, err := db.Exec("UPDATE group_members SET role=? WHERE group_id=? AND user_id=?", req.Role, groupID, req.TargetUserID)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update member role")
		return
	}
	affected, _ := result.RowsAffected()
	if affected == 0 {
		jsonError(w, 404, "USER_NOT_FOUND", "member not found in group")
		return
	}
	log.Printf("[Group] role changed: group=%s target=%s role=%s by %s", groupID, req.TargetUserID, req.Role, userID)
	jsonResponse(w, 200, map[string]interface{}{"groupId": groupID, "targetUserId": req.TargetUserID, "role": req.Role})
}

func handleUpdateGroupName(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/groups/"), "/")
	groupID := parts[0]
	var role string
	if err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role); err != nil || (role != "OWNER" && role != "ADMIN") {
		jsonError(w, 403, "NOT_ADMIN", "insufficient permissions")
		return
	}
	var req struct {
		Name string `json:"name"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Name == "" {
		jsonError(w, 400, "INVALID_PARAMS", "name required")
		return
	}
	if len(req.Name) > maxNameLen {
		jsonError(w, 400, "INVALID_NAME", "group name too long (max 32)")
		return
	}
	db.Exec("UPDATE groups_table SET name=? WHERE id=?", req.Name, groupID)

	eventPayload := wsEvent("group_name_updated", map[string]interface{}{
		"groupId": groupID, "name": req.Name,
	})
	convPayload := wsEvent("conversation_updated", map[string]interface{}{
		"conversationId": groupID,
	})
	rows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", groupID)
	if err == nil {
		for rows.Next() {
			var uid string
			rows.Scan(&uid)
			if uid != userID {
				hub.sendToUser(uid, eventPayload)
				hub.sendToUser(uid, convPayload)
			}
		}
		rows.Close()
	}

	jsonResponse(w, 200, map[string]interface{}{"groupId": groupID, "name": req.Name})
}

func handleUpdateAnnouncement(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/groups/"), "/")
	groupID := parts[0]
	var role string
	if err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role); err != nil || (role != "OWNER" && role != "ADMIN") {
		jsonError(w, 403, "NOT_ADMIN", "insufficient permissions")
		return
	}
	var req struct {
		Announcement string `json:"announcement"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	if len(req.Announcement) > maxAnnounceLen {
		jsonError(w, 400, "INVALID_ANNOUNCEMENT", "announcement too long (max 1000)")
		return
	}
	db.Exec("UPDATE groups_table SET announcement=? WHERE id=?", req.Announcement, groupID)

	eventPayload := wsEvent("group_announcement_updated", map[string]interface{}{
		"groupId": groupID, "announcement": req.Announcement,
	})
	rows, err := db.Query("SELECT user_id FROM group_members WHERE group_id=?", groupID)
	if err == nil {
		for rows.Next() {
			var uid string
			rows.Scan(&uid)
			if uid != userID {
				hub.sendToUser(uid, eventPayload)
			}
		}
		rows.Close()
	}

	jsonResponse(w, 200, map[string]interface{}{"groupId": groupID, "announcement": req.Announcement})
}
