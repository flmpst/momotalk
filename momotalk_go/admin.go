package main

import (
	"encoding/json"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"
)

func adminOnly(next http.HandlerFunc) http.HandlerFunc {
	return authenticate(func(w http.ResponseWriter, r *http.Request) {
		userID := getUserID(r)
		var role string
		err := db.QueryRow("SELECT role FROM users WHERE id=?", userID).Scan(&role)
		if err != nil || role != "admin" {
			jsonError(w, 403, "FORBIDDEN", "admin access required")
			return
		}
		next(w, r)
	})
}

func handleAdminStats(w http.ResponseWriter, r *http.Request) {
	var userCount, postCount, groupCount, msgCount, onlineCount int
	db.QueryRow("SELECT COUNT(*) FROM users").Scan(&userCount)
	db.QueryRow("SELECT COUNT(*) FROM posts WHERE deleted_at IS NULL").Scan(&postCount)
	db.QueryRow("SELECT COUNT(*) FROM groups_table").Scan(&groupCount)
	db.QueryRow("SELECT COUNT(*) FROM messages WHERE deleted_at IS NULL").Scan(&msgCount)
	log.Printf("[Admin] stats: users=%d posts=%d groups=%d msgs=%d", userCount, postCount, groupCount, msgCount)

	hub.mu.RLock()
	onlineCount = len(hub.sessions)
	hub.mu.RUnlock()

	jsonResponse(w, 200, map[string]interface{}{
		"users":     userCount,
		"posts":     postCount,
		"groups":    groupCount,
		"messages":  msgCount,
		"online":    onlineCount,
		"version":   "2.0.0",
	})
}

func handleAdminUsers(w http.ResponseWriter, r *http.Request) {
	rows, err := db.Query(`SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code,
		COALESCE(role,'user'), COALESCE(banned,0), COALESCE(banned_until,''),
		COALESCE(last_seen,''), COALESCE(created_at,'')
		FROM users ORDER BY created_at DESC`)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to query users")
		return
	}
	defer rows.Close()
	var result []User
	for rows.Next() {
		var u User
		rows.Scan(&u.ID, &u.Name, &u.Avatar, &u.Bio, &u.FriendCode,
			&u.Role, &u.Banned, &u.BannedUntil, &u.LastSeen, &u.CreatedAt)
		result = append(result, u)
	}
	if err := rows.Err(); err != nil {
		log.Printf("[Admin] rows iteration error: %v", err)
	}
	if result == nil {
		result = []User{}
	}
	// Auto-unban expired bans
	for i, u := range result {
		if u.Banned && u.BannedUntil != "" {
			banned, _ := isBanned(u.ID)
			result[i].Banned = banned
			if !banned {
				result[i].BannedUntil = ""
			}
		}
	}
	jsonResponse(w, 200, result)
}

func handleAdminRoleChange(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimPrefix(r.URL.Path, "/api/admin/users/")
	parts := strings.Split(path, "/")
	if len(parts) < 2 || parts[1] != "role" {
		jsonError(w, 400, "INVALID_PARAMS", "invalid path")
		return
	}
	targetID := parts[0]

	var req struct {
		Role string `json:"role"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || (req.Role != "user" && req.Role != "admin") {
		jsonError(w, 400, "INVALID_PARAMS", "role must be 'user' or 'admin'")
		return
	}

	userID := getUserID(r)
	if targetID == userID {
		jsonError(w, 400, "SELF_ROLE", "cannot change your own role")
		return
	}

	result, err := db.Exec("UPDATE users SET role=? WHERE id=?", req.Role, targetID)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update role")
		return
	}
	affected, _ := result.RowsAffected()
	if affected == 0 {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	log.Printf("[Admin] role changed: user=%s role=%s by %s", targetID, req.Role, userID)
	jsonResponse(w, 200, map[string]interface{}{"userId": targetID, "role": req.Role})
}

func handleAdminBan(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimPrefix(r.URL.Path, "/api/admin/users/")
	parts := strings.Split(path, "/")
	if len(parts) < 2 {
		jsonError(w, 400, "INVALID_PARAMS", "invalid path")
		return
	}
	targetID := parts[0]

	userID := getUserID(r)
	if targetID == userID {
		jsonError(w, 400, "SELF_BAN", "cannot ban yourself")
		return
	}

	if parts[1] == "unban" {
		db.Exec("UPDATE users SET banned=0, banned_until=NULL WHERE id=?", targetID)
		log.Printf("[Admin] unbanned: user=%s by %s", targetID, userID)
		jsonResponse(w, 200, map[string]interface{}{"userId": targetID, "banned": false})
		return
	}

	var dur string
	if r.Method == "PUT" {
		var req struct {
			Duration string `json:"duration"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
			return
		}
		dur = req.Duration
	}

	isPermanent := dur == ""
	var until string
	if !isPermanent {
		d, err := parseDuration(dur)
		if err != nil || d <= 0 {
			jsonError(w, 400, "INVALID_DURATION", "invalid duration: "+dur)
			return
		}
		until = time.Now().UTC().Add(d).Format(time.RFC3339)
	}
	_, err := db.Exec("UPDATE users SET banned=1, banned_until=?, token_version = COALESCE(token_version,0) + 1 WHERE id=?", until, targetID)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to ban user")
		return
	}
	log.Printf("[Admin] banned: user=%s until=%s by %s", targetID, until, userID)

	hub.mu.RLock()
	sessions := hub.sessions[targetID]
	hub.mu.RUnlock()
	for _, s := range sessions {
		s.Disconnect("banned")
	}

	if isPermanent {
		dbExecLog("DELETE FROM conversations WHERE type='PRIVATE' AND user_id=?", targetID)
	}

	jsonResponse(w, 200, map[string]interface{}{"userId": targetID, "banned": true, "bannedUntil": until})
}

func handleAdminSessions(w http.ResponseWriter, r *http.Request) {
	hub.mu.RLock()
	allSessions := make([]map[string]interface{}, 0)
	for _, sl := range hub.sessions {
		for _, s := range sl {
			allSessions = append(allSessions, map[string]interface{}{
				"id":         s.ID,
				"userId":     s.UserID,
				"device":     s.Device,
				"connected":  s.Connected,
				"remoteAddr": s.RemoteAddr,
			})
		}
	}
	hub.mu.RUnlock()
	if allSessions == nil {
		allSessions = []map[string]interface{}{}
	}
	jsonResponse(w, 200, allSessions)
}

func handleAdminSessionsKick(w http.ResponseWriter, r *http.Request) {
	if r.Method != "DELETE" {
		jsonError(w, 405, "METHOD_NOT_ALLOWED", "use DELETE")
		return
	}
	sessionID := strings.TrimPrefix(r.URL.Path, "/api/admin/sessions/")
	userID := getUserID(r)
	if hub.kickSession(sessionID) {
		log.Printf("[Admin] session kicked: %s by %s", sessionID, userID)
		jsonResponse(w, 200, map[string]bool{"kicked": true})
	} else {
		jsonError(w, 404, "SESSION_NOT_FOUND", "session not found")
	}
}

func parseDuration(s string) (time.Duration, error) {
	s = strings.TrimSpace(s)
	if s == "" {
		return 0, nil
	}
	// Try Go's built-in parser (supports 300ms, 1.5h, 2h45m, etc.)
	if d, err := time.ParseDuration(s); err == nil {
		return d, nil
	}
	// Support "d" suffix for days (e.g., "3d")
	if strings.HasSuffix(s, "d") {
		n, err := strconv.Atoi(strings.TrimSuffix(s, "d"))
		if err != nil {
			return 0, err
		}
		return time.Duration(n) * 24 * time.Hour, nil
	}
	return 0, nil
}
