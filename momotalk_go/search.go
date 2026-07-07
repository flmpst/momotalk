package main

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
)

func handleSearch(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	searchType := r.URL.Query().Get("type")
	query := r.URL.Query().Get("q")
	limitStr := r.URL.Query().Get("limit")
	convID := r.URL.Query().Get("conversationId")

	if query == "" {
		jsonError(w, 400, "INVALID_PARAMS", "search keyword required")
		return
	}
	limit := 20
	if limitStr != "" {
		fmt.Sscanf(limitStr, "%d", &limit)
	}
	if limit <= 0 || limit > 50 {
		limit = 20
	}

	switch strings.ToUpper(searchType) {
	case "GROUP":
		handleSearchGroupsImpl(w, query, limit)
	case "POST":
		handleSearchPostsImpl(w, userID, query, limit)
	case "MESSAGE":
		handleSearchMessagesImpl(w, userID, query, limit, convID)
	default:
		handleSearchUsersImpl(w, query, limit)
	}
}

func escapeLike(s string) string {
	s = strings.ReplaceAll(s, "\\", "\\\\")
	s = strings.ReplaceAll(s, "%", "\\%")
	s = strings.ReplaceAll(s, "_", "\\_")
	return s
}

func handleSearchUsersImpl(w http.ResponseWriter, q string, limit int) {
	p := "%" + escapeLike(q) + "%"
	rows, err := db.Query(`SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code
		FROM users WHERE name LIKE ? OR friend_code LIKE ? LIMIT ?`,
		p, p, limit)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, name, avatar, bio, fc string
		rows.Scan(&id, &name, &avatar, &bio, &fc)
		result = append(result, map[string]interface{}{
			"id": id, "name": name, "avatar": avatar, "bio": bio, "friendCode": fc,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Search] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleSearchGroupsImpl(w http.ResponseWriter, q string, limit int) {
	p := "%" + escapeLike(q) + "%"
	rows, err := db.Query(`SELECT id, name, group_code, COALESCE(avatar,''), created_at
		FROM groups_table WHERE name LIKE ? LIMIT ?`, p, limit)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, name, groupCode, avatar, createdAt string
		rows.Scan(&id, &name, &groupCode, &avatar, &createdAt)
		result = append(result, map[string]interface{}{
			"id": id, "name": name, "groupCode": groupCode, "avatar": avatar, "createdAt": createdAt,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Search] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleSearchPostsImpl(w http.ResponseWriter, userID, q string, limit int) {
	p := "%" + escapeLike(q) + "%"
	rows, err := db.Query(`SELECT p.id, p.user_id, u.name, COALESCE(u.avatar,''), p.content, p.images,
		COALESCE(p.video,''), p.channel, p.likes_count, p.comments_count, p.created_at,
		CASE WHEN pl.user_id IS NOT NULL THEN 1 ELSE 0 END as liked
		FROM posts p JOIN users u ON p.user_id = u.id
		LEFT JOIN post_likes pl ON p.id = pl.post_id AND pl.user_id = ?
		WHERE p.content LIKE ? AND p.channel IN ('PUBLIC', 'FRIENDS')
		ORDER BY p.created_at DESC LIMIT ?`,
		userID, p, limit)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var posts []map[string]interface{}
	for rows.Next() {
		var id, uid, name, avatar, content, images, video, ch string
		var likesCount, commentsCount int
		var createdAt string
		var liked int
		rows.Scan(&id, &uid, &name, &avatar, &content, &images, &video, &ch, &likesCount, &commentsCount, &createdAt, &liked)
		var imageArr []string
		json.Unmarshal([]byte(images), &imageArr)
		if imageArr == nil {
			imageArr = []string{}
		}
		posts = append(posts, map[string]interface{}{
			"id": id, "userId": uid, "userName": name, "avatar": avatar,
			"content": content, "images": imageArr, "video": video,
			"channel": ch, "likesCount": likesCount, "commentsCount": commentsCount,
			"liked": liked == 1, "createdAt": createdAt,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Search] rows iteration error: %v", err)
	}
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}

func handleSearchMessagesImpl(w http.ResponseWriter, userID, q string, limit int, convID string) {
	p := "%" + escapeLike(q) + "%"
	query := `SELECT m.id, m.conversation_id, m.sender_id, m.content, m.created_at,
		u.id, u.name, COALESCE(u.avatar,'')
		FROM messages m JOIN users u ON m.sender_id = u.id
		WHERE m.content LIKE ? AND m.deleted_at IS NULL`
	args := []interface{}{p}

	if convID != "" {
		query += " AND m.conversation_id = ? AND ? IN (SELECT user_id FROM conversations WHERE id=?)"
		args = append(args, convID, userID, convID)
	} else {
		query += " AND m.conversation_id IN (SELECT id FROM conversations WHERE user_id = ?)"
		args = append(args, userID)
	}

	query += " ORDER BY m.created_at DESC LIMIT ?"
	args = append(args, limit)

	rows, err := db.Query(query, args...)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, cID, senderID, content, createdAt, sID, sName, sAvatar string
		rows.Scan(&id, &cID, &senderID, &content, &createdAt, &sID, &sName, &sAvatar)
		result = append(result, map[string]interface{}{
			"id": id, "conversationId": cID, "senderId": senderID,
			"content": content, "createdAt": createdAt,
			"sender": map[string]string{"id": sID, "name": sName, "avatar": sAvatar},
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Search] rows iteration error: %v", err)
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}
