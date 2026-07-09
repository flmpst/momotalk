package main

import (
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
)

func ensureAdminUser() {
	adminUser := os.Getenv("ADMIN_USER")
	adminPass := os.Getenv("ADMIN_PASSWORD")
	if adminUser == "" || adminPass == "" {
		return
	}
	var exists int
	if err := db.QueryRow("SELECT COUNT(*) FROM users WHERE name=?", adminUser).Scan(&exists); err != nil {
		log.Printf("[Auth] failed to check admin existence: %v", err)
		return
	}
	if exists > 0 {
		log.Printf("[Auth] admin user '%s' already exists", adminUser)
		return
	}
	if len(adminPass) < 8 {
		log.Printf("[Auth] ADMIN_PASSWORD too short (< 8), skipping auto-admin")
		return
	}
	hashed, err := bcrypt.GenerateFromPassword([]byte(adminPass), bcryptCost)
	if err != nil {
		log.Printf("[Auth] failed to hash admin password: %v", err)
		return
	}
	id := genID()
	fc := genFriendCode()
	_, err = db.Exec("INSERT INTO users (id, name, password, friend_code, role) VALUES (?, ?, ?, ?, 'admin')",
		id, adminUser, string(hashed), fc)
	if err != nil {
		log.Printf("[Auth] failed to create admin user: %v", err)
		return
	}
	log.Printf("[Auth] auto-created admin user: %s", adminUser)
}

func handleRegister(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Name == "" || req.Password == "" {
		jsonError(w, 400, "INVALID_PARAMS", "username and password required")
		return
	}
	if len(req.Name) > maxNameLen {
		jsonError(w, 400, "INVALID_NAME", "username too long (max 32)")
		return
	}
	if len(req.Password) < 8 {
		jsonError(w, 400, "WEAK_PASSWORD", "password must be at least 8 characters")
		return
	}
	hasLetters := false
	hasDigits := false
	for _, c := range req.Password {
		if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') {
			hasLetters = true
		} else if c >= '0' && c <= '9' {
			hasDigits = true
		}
	}
	if !hasLetters || !hasDigits {
		jsonError(w, 400, "WEAK_PASSWORD", "password must contain both letters and digits")
		return
	}
	hashed, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcryptCost)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to hash password")
		return
	}
	id := genID()
	friendCode := genFriendCode()

	_, err = db.Exec("INSERT INTO users (id, name, password, friend_code, role) VALUES (?, ?, ?, ?, 'user')",
		id, req.Name, string(hashed), friendCode)
	if err != nil {
		jsonError(w, 409, "USER_EXISTS", "username already taken")
		return
	}
	log.Printf("[Auth] registered: %s role=user", req.Name)
	jsonResponse(w, 201, map[string]string{"id": id, "name": req.Name, "friendCode": friendCode, "role": "user"})
}

func handleLogin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	var user User
	err := db.QueryRow("SELECT id, name, password, friend_code, COALESCE(role,'user'), COALESCE(banned,0), COALESCE(banned_until,''), COALESCE(token_version,0) FROM users WHERE name=?", req.Name).
		Scan(&user.ID, &user.Name, &user.Password, &user.FriendCode, &user.Role, &user.Banned, &user.BannedUntil, &user.TokenVersion)
	if err != nil || bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(req.Password)) != nil {
		jsonError(w, 401, "AUTH_FAILED", "invalid username or password")
		return
	}
	if user.Banned {
		if user.BannedUntil != "" {
			t, parseErr := time.Parse(time.RFC3339, user.BannedUntil)
			if parseErr == nil && time.Now().UTC().Before(t) {
				jsonError(w, 403, "BANNED", "account is banned until "+user.BannedUntil)
				return
			} else if parseErr == nil {
				db.Exec("UPDATE users SET banned=0, banned_until=NULL WHERE id=?", user.ID)
			}
		} else {
			jsonError(w, 403, "BANNED", "account is banned")
			return
		}
	}
	now := time.Now()
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId":        user.ID,
		"tokenVersion":  user.TokenVersion,
		"exp":           now.Add(30 * 24 * time.Hour).Unix(),
		"iat":           now.Unix(),
		"iss":           "momotalk",
		"jti":           genID(),
	})
	tokenStr, err := token.SignedString(jwtSecret)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to sign token")
		return
	}
	log.Printf("[Auth] login: id=%s role=%s", user.ID, user.Role)
	jsonResponse(w, 200, map[string]string{"id": user.ID, "name": user.Name, "token": tokenStr, "friendCode": user.FriendCode, "role": user.Role})
}

func handleGetMe(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var user User
	err := db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(role,'user'), COALESCE(banned,0), COALESCE(banned_until,''), COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", userID).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.Role, &user.Banned, &user.BannedUntil, &user.LastSeen, &user.CreatedAt)
	if err != nil {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	jsonResponse(w, 200, user)
}

func handleUpdateProfile(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		Name           *string `json:"name"`
		Bio            *string `json:"bio"`
		Avatar         *string `json:"avatar"`
		Password       *string `json:"password"`
		CurrentPassword *string `json:"currentPassword"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	sets := []string{}
	args := []interface{}{}
	if req.Name != nil {
		if len(*req.Name) == 0 || len(*req.Name) > maxNameLen {
			jsonError(w, 400, "INVALID_NAME", "name must be 1-32 characters")
			return
		}
		sets = append(sets, "name=?")
		args = append(args, *req.Name)
	}
	if req.Bio != nil {
		if len(*req.Bio) > maxBioLen {
			jsonError(w, 400, "INVALID_BIO", "bio too long (max 200)")
			return
		}
		sets = append(sets, "bio=?")
		args = append(args, *req.Bio)
	}
	if req.Avatar != nil {
		sets = append(sets, "avatar=?")
		args = append(args, *req.Avatar)
	}
	if req.Password != nil && strings.TrimSpace(*req.Password) != "" {
		if req.CurrentPassword == nil || *req.CurrentPassword == "" {
			jsonError(w, 400, "NEED_CURRENT_PASSWORD", "current password required to change password")
			return
		}
		var currentHash string
		if err := db.QueryRow("SELECT password FROM users WHERE id=?", userID).Scan(&currentHash); err != nil {
			jsonError(w, 500, "INTERNAL_ERROR", "failed to verify current password")
			return
		}
		if bcrypt.CompareHashAndPassword([]byte(currentHash), []byte(*req.CurrentPassword)) != nil {
			jsonError(w, 403, "WRONG_PASSWORD", "current password is incorrect")
			return
		}
		if len(*req.Password) < 8 {
			jsonError(w, 400, "WEAK_PASSWORD", "password must be at least 8 characters")
			return
		}
		hashed, err := bcrypt.GenerateFromPassword([]byte(*req.Password), bcryptCost)
		if err != nil {
			jsonError(w, 500, "INTERNAL_ERROR", "failed to hash password")
			return
		}
		sets = append(sets, "password=?")
		args = append(args, string(hashed))
	}
	if len(sets) == 0 {
		jsonError(w, 400, "NO_CHANGES", "no fields to update")
		return
	}
	args = append(args, userID)
	if _, err := db.Exec("UPDATE users SET "+strings.Join(sets, ", ")+" WHERE id=?", args...); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to update profile")
		return
	}
	var user User
	db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(role,'user'), COALESCE(banned,0), COALESCE(banned_until,''), COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", userID).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.Role, &user.Banned, &user.BannedUntil, &user.LastSeen, &user.CreatedAt)
	log.Printf("[Auth] profile updated: user=%s", userID)
	jsonResponse(w, 200, user)
}

func handleGetUser(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	id := strings.TrimPrefix(r.URL.Path, "/api/users/")
	id = strings.Split(id, "?")[0]
	var user User
	err := db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(role,'user'), COALESCE(banned,0), COALESCE(banned_until,''), COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", id).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.Role, &user.Banned, &user.BannedUntil, &user.LastSeen, &user.CreatedAt)
	if err != nil {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	var isFollowing bool
	db.QueryRow("SELECT COUNT(*) FROM follows WHERE follower_id=? AND following_id=?", userID, id).Scan(&isFollowing)
	var isFriend bool
	db.QueryRow("SELECT COUNT(*) FROM contacts WHERE owner_id=? AND friend_id=?", userID, id).Scan(&isFriend)
	jsonResponse(w, 200, map[string]interface{}{
		"id": user.ID, "name": user.Name, "avatar": user.Avatar, "bio": user.Bio,
		"friendCode": user.FriendCode, "role": user.Role, "banned": user.Banned,
		"bannedUntil": nullStr(user.BannedUntil), "lastSeen": nullStr(user.LastSeen),
		"createdAt": user.CreatedAt, "isFollowing": isFollowing, "isFriend": isFriend, "online": hub.userHasSession(id),
	})
}

func handleSystemConfig(w http.ResponseWriter, r *http.Request) {
	jsonResponse(w, 200, map[string]interface{}{
		"maxUploadSize":          33554432,
		"maxImageCount":          9,
		"supportedMessageTypes":  []string{"TEXT", "IMAGE", "VIDEO", "FILE", "VOICE", "SYSTEM"},
		"supportedChannels":      []string{"PUBLIC", "FRIENDS"},
		"serverVersion":          "2.0.0",
	})
}

func handleSystemCapabilities(w http.ResponseWriter, r *http.Request) {
	jsonResponse(w, 200, map[string]interface{}{
		"features": map[string]interface{}{
			"timeline":        true,
			"groups":          true,
			"voice":           false,
			"messageEdit":     true,
			"messageRevoke":   true,
			"messageDelete":   true,
			"messageForward":  true,
			"messageSearch":   true,
			"friendSystem":    true,
			"followSystem":    true,
			"admin":           true,
			"multiDevice":     true,
			"readReceipts":    true,
			"fileUpload":      true,
			"imageUpload":     true,
			"videoUpload":     true,
		},
	})
}
