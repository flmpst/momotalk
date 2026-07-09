package main

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"time"
)

func handleCreatePost(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		Content       string   `json:"content"`
		Images        []string `json:"images"`
		Video         string   `json:"video"`
		Channel       string   `json:"channel"`
		ReplyToPostID string   `json:"replyToPostId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	if req.Content == "" && len(req.Images) == 0 && req.Video == "" {
		jsonError(w, 400, "EMPTY_CONTENT", "content required")
		return
	}
	if len(req.Content) > maxContentLen {
		jsonError(w, 400, "CONTENT_TOO_LONG", "content too long (max 5000)")
		return
	}
	channel := req.Channel
	if channel == "" {
		channel = "PUBLIC"
	}
	imagesJSON := "[]"
	if len(req.Images) > 0 {
		if b, err := json.Marshal(req.Images); err == nil {
			imagesJSON = string(b)
		}
	}
	postID := genID()
	log.Printf("[Timeline] create post: user=%s post=%s channel=%s", userID, postID, channel)
	dbExecLog("INSERT INTO posts (id, user_id, content, images, video, channel, reply_to_post_id) VALUES (?, ?, ?, ?, ?, ?, ?)",
		postID, userID, req.Content, imagesJSON, req.Video, channel, nullStr(req.ReplyToPostID))
	peer := getPeer(userID)
	jsonResponse(w, 200, Post{
		ID: postID, UserID: userID, UserName: peer.Name, Avatar: peer.Avatar,
		Content: req.Content, Images: req.Images, Video: req.Video,
		Channel: channel, ReplyToPostID: req.ReplyToPostID,
		CreatedAt: time.Now().UTC().Format(time.RFC3339),
	})
}

func handleGetTimeline(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	channel := r.URL.Query().Get("channel")
	sort := r.URL.Query().Get("sort")
	limit := 20
	if l := r.URL.Query().Get("limit"); l != "" {
		fmt.Sscanf(l, "%d", &limit)
	}
	lastID := r.URL.Query().Get("lastId")

	query := `SELECT p.id, p.user_id, u.name, COALESCE(u.avatar,''), p.content, p.images,
		COALESCE(p.video,''), p.channel, COALESCE(p.reply_to_post_id,''),
		p.likes_count, p.comments_count, p.created_at,
		CASE WHEN pl.user_id IS NOT NULL THEN 1 ELSE 0 END as liked
		FROM posts p JOIN users u ON p.user_id = u.id
		LEFT JOIN post_likes pl ON p.id = pl.post_id AND pl.user_id = ?`

	var whereClause string
	args := []interface{}{userID}

	switch channel {
	case "PUBLIC":
		whereClause = " WHERE p.channel = 'PUBLIC'"
	case "FRIENDS":
		whereClause = " WHERE p.user_id IN (SELECT friend_id FROM contacts WHERE owner_id = ?)"
		args = append(args, userID)
	case "FOLLOWING":
		whereClause = " WHERE p.user_id IN (SELECT following_id FROM follows WHERE follower_id = ?)"
		args = append(args, userID)
	case "MY_POSTS":
		whereClause = " WHERE p.user_id = ?"
		args = append(args, userID)
	case "":
		whereClause = " WHERE p.channel = 'PUBLIC' OR p.user_id = ? OR p.user_id IN (SELECT friend_id FROM contacts WHERE owner_id = ?) OR p.user_id IN (SELECT following_id FROM follows WHERE follower_id = ?)"
		args = append(args, userID, userID, userID)
	default:
		if strings.HasPrefix(channel, "USER:") {
			uid := strings.TrimPrefix(channel, "USER:")
			if uid != userID {
				var cnt int
				db.QueryRow("SELECT COUNT(*) FROM contacts WHERE owner_id=? AND friend_id=?", userID, uid).Scan(&cnt)
				if cnt == 0 {
					whereClause = " WHERE p.user_id = ? AND p.channel = 'PUBLIC'"
					args = append(args, uid)
				} else {
					whereClause = " WHERE p.user_id = ?"
					args = append(args, uid)
				}
			} else {
				whereClause = " WHERE p.user_id = ?"
				args = append(args, uid)
			}
		} else if strings.HasPrefix(channel, "GROUP:") {
			gid := strings.TrimPrefix(channel, "GROUP:")
			whereClause = " WHERE p.channel = ?"
			args = append(args, "GROUP:"+gid)
		} else {
			whereClause = " WHERE p.channel = ?"
			args = append(args, channel)
		}
	}

	query += whereClause
	if lastID != "" {
		var cursorTime string
		if err := db.QueryRow("SELECT created_at FROM posts WHERE id=?", lastID).Scan(&cursorTime); err == nil && cursorTime != "" {
			query += " AND p.created_at < ?"
			args = append(args, cursorTime)
		}
	}
	switch sort {
	case "hot":
		query += " ORDER BY (p.likes_count + p.comments_count) DESC, p.created_at DESC LIMIT ?"
	default:
		query += " ORDER BY p.created_at DESC LIMIT ?"
	}
	args = append(args, limit)

	rows, err := db.Query(query, args...)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()

	var posts []map[string]interface{}
	for rows.Next() {
		var id, uid, name, avatar, content, images, video, ch, replyTo string
		var likesCount, commentsCount int
		var createdAt string
		var liked int
		rows.Scan(&id, &uid, &name, &avatar, &content, &images, &video, &ch, &replyTo,
			&likesCount, &commentsCount, &createdAt, &liked)
		var imageArr []string
		json.Unmarshal([]byte(images), &imageArr)
		if imageArr == nil {
			imageArr = []string{}
		}
		posts = append(posts, map[string]interface{}{
			"id": id, "userId": uid, "userName": name, "avatar": avatar,
			"content": content, "images": imageArr, "video": video,
			"channel": ch, "replyToPostId": nullStr(replyTo),
			"likesCount": likesCount, "commentsCount": commentsCount,
			"liked": liked == 1, "createdAt": createdAt,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Timeline] rows iteration error: %v", err)
	}
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}

func handleDeletePost(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	postID := strings.TrimPrefix(r.URL.Path, "/api/posts/")
	var ownerID string
	if err := db.QueryRow("SELECT user_id FROM posts WHERE id=?", postID).Scan(&ownerID); err != nil {
		jsonError(w, 404, "POST_NOT_FOUND", "post not found")
		return
	}
	if ownerID != userID {
		jsonError(w, 403, "NOT_POST_OWNER", "can only delete your own posts")
		return
	}
	dbExecLog("DELETE FROM post_comments WHERE post_id=?", postID)
	dbExecLog("DELETE FROM post_likes WHERE post_id=?", postID)
	dbExecLog("DELETE FROM posts WHERE id=?", postID)
	jsonResponse(w, 200, nil)
}

func handleLikePost(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	postID := strings.TrimPrefix(r.URL.Path, "/api/posts/")
	postID = strings.TrimSuffix(postID, "/like")

	tx, err := db.Begin()
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "database error")
		return
	}
	defer tx.Rollback()

	var cnt int
	tx.QueryRow("SELECT COUNT(*) FROM post_likes WHERE user_id=? AND post_id=?", userID, postID).Scan(&cnt)
	if cnt > 0 {
		log.Printf("[Timeline] unlike: user=%s post=%s", userID, postID)
		tx.Exec("DELETE FROM post_likes WHERE user_id=? AND post_id=?", userID, postID)
		tx.Exec("UPDATE posts SET likes_count = likes_count - 1 WHERE id=? AND likes_count > 0", postID)
		tx.Commit()
		jsonResponse(w, 200, map[string]bool{"liked": false})
	} else {
		log.Printf("[Timeline] like: user=%s post=%s", userID, postID)
		tx.Exec("INSERT INTO post_likes (user_id, post_id) VALUES (?, ?)", userID, postID)
		tx.Exec("UPDATE posts SET likes_count = likes_count + 1 WHERE id=?", postID)
		tx.Commit()

		peer := getPeer(userID)
		var postOwnerID string
		db.QueryRow("SELECT user_id FROM posts WHERE id=?", postID).Scan(&postOwnerID)
		if postOwnerID != userID {
			hub.sendToUser(postOwnerID, wsEvent("new_like", map[string]interface{}{
				"postId": postID, "userId": userID, "userName": peer.Name,
			}))
		}

		jsonResponse(w, 200, map[string]bool{"liked": true})
	}
}

func handlePostComments(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/posts/"), "/")
	postID := parts[0]

	if r.Method == "POST" {
		var req struct {
			Content          string `json:"content"`
			ReplyToCommentID string `json:"replyToCommentId"`
		}
		if err := decodeJSON(r, &req); err != nil || req.Content == "" {
			jsonError(w, 400, "EMPTY_CONTENT", "comment content required")
			return
		}
		if len(req.Content) > maxCommentLen {
			jsonError(w, 400, "CONTENT_TOO_LONG", "comment too long (max 2000)")
			return
		}
		commentID := genID()
		dbExecLog("INSERT INTO post_comments (id, post_id, user_id, content, reply_to_comment_id) VALUES (?, ?, ?, ?, ?)",
			commentID, postID, userID, req.Content, nullStr(req.ReplyToCommentID))
		dbExecLog("UPDATE posts SET comments_count = comments_count + 1 WHERE id=?", postID)
		peer := getPeer(userID)

		var postOwnerID string
		db.QueryRow("SELECT user_id FROM posts WHERE id=?", postID).Scan(&postOwnerID)
		commentPayload := map[string]interface{}{
			"postId": postID,
			"comment": map[string]interface{}{
				"id": commentID, "userId": userID, "userName": peer.Name, "avatar": peer.Avatar,
				"content": req.Content, "replyToCommentId": req.ReplyToCommentID,
				"createdAt": time.Now().UTC().Format(time.RFC3339),
			},
		}
		if postOwnerID != userID {
			hub.sendToUser(postOwnerID, wsEvent("new_comment", commentPayload))
		}

		jsonResponse(w, 200, Comment{
			ID: commentID, UserID: userID, UserName: peer.Name, Avatar: peer.Avatar,
			Content: req.Content, ReplyToCommentID: req.ReplyToCommentID,
			CreatedAt: time.Now().UTC().Format(time.RFC3339),
		})
	} else {
		cRows, err := db.Query(`SELECT pc.id, pc.user_id, u.name, COALESCE(u.avatar,''), pc.content,
			COALESCE(pc.reply_to_comment_id,''), pc.created_at
			FROM post_comments pc JOIN users u ON pc.user_id = u.id
			WHERE pc.post_id = ? ORDER BY pc.created_at ASC`, postID)
		if err != nil {
			jsonResponse(w, 200, []interface{}{})
			return
		}
		defer cRows.Close()
	var comments []map[string]interface{}
	for cRows.Next() {
		var id, uid, name, avatar, content, replyTo, createdAt string
		cRows.Scan(&id, &uid, &name, &avatar, &content, &replyTo, &createdAt)
		comments = append(comments, map[string]interface{}{
			"id": id, "userId": uid, "userName": name, "avatar": avatar,
			"content": content, "replyToCommentId": nullStr(replyTo), "createdAt": createdAt,
		})
	}
	if err := cRows.Err(); err != nil {
		log.Printf("[Timeline] rows iteration error: %v", err)
	}
	if comments == nil {
			comments = []map[string]interface{}{}
		}
		jsonResponse(w, 200, comments)
	}
}

func handleGetUserPosts(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimPrefix(r.URL.Path, "/api/users/")
	parts := strings.Split(path, "/")
	if len(parts) < 2 {
		jsonError(w, 400, "INVALID_PARAMS", "invalid path format")
		return
	}
	userID := getUserID(r)
	targetUserID := parts[0]
	var channelFilter string
	if targetUserID != userID {
		var cnt int
		db.QueryRow("SELECT COUNT(*) FROM contacts WHERE owner_id=? AND friend_id=?", userID, targetUserID).Scan(&cnt)
		if cnt == 0 {
			channelFilter = " AND p.channel = 'PUBLIC'"
		}
	}
	rows, err := db.Query(`SELECT p.id, p.user_id, u.name, COALESCE(u.avatar,''), p.content, p.images,
		COALESCE(p.video,''), p.channel, p.likes_count, p.comments_count, p.created_at
		FROM posts p JOIN users u ON p.user_id = u.id WHERE p.user_id = ?`+channelFilter+` ORDER BY p.created_at DESC LIMIT 20`, targetUserID)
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
		rows.Scan(&id, &uid, &name, &avatar, &content, &images, &video, &ch, &likesCount, &commentsCount, &createdAt)
		var imageArr []string
		json.Unmarshal([]byte(images), &imageArr)
		if imageArr == nil {
			imageArr = []string{}
		}
		posts = append(posts, map[string]interface{}{
			"id": id, "userId": uid, "userName": name, "avatar": avatar,
			"content": content, "images": imageArr, "video": video,
			"channel": ch, "likesCount": likesCount, "commentsCount": commentsCount, "createdAt": createdAt,
		})
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Timeline] rows iteration error: %v", err)
	}
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}
