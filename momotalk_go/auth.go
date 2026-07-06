package main

import (
	"database/sql"
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
)

func handleRegister(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Name == "" || req.Password == "" {
		jsonError(w, 400, "INVALID_PARAMS", "username and password required")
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
	_, err = db.Exec("INSERT INTO users (id, name, password, friend_code) VALUES (?, ?, ?, ?)",
		id, req.Name, string(hashed), friendCode)
	if err != nil {
		jsonError(w, 409, "USER_EXISTS", "username already taken")
		return
	}
	log.Printf("[Auth] registered: %s", req.Name)
	jsonResponse(w, 200, map[string]string{"id": id, "name": req.Name, "friendCode": friendCode})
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
	err := db.QueryRow("SELECT id, name, password, friend_code FROM users WHERE name=?", req.Name).
		Scan(&user.ID, &user.Name, &user.Password, &user.FriendCode)
	if err != nil || bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(req.Password)) != nil {
		jsonError(w, 401, "AUTH_FAILED", "invalid username or password")
		return
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId": user.ID, "exp": time.Now().Add(30 * 24 * time.Hour).Unix(),
	})
	tokenStr, err := token.SignedString(jwtSecret)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to sign token")
		return
	}
	log.Printf("[Auth] login: %s", user.Name)
	jsonResponse(w, 200, map[string]string{"id": user.ID, "name": user.Name, "token": tokenStr, "friendCode": user.FriendCode})
}

func handleGetMe(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var user User
	err := db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", userID).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.LastSeen, &user.CreatedAt)
	if err != nil {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	jsonResponse(w, 200, user)
}

func handleUpdateProfile(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		Name     *string `json:"name"`
		Bio      *string `json:"bio"`
		Avatar   *string `json:"avatar"`
		Password *string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "invalid request body")
		return
	}
	sets := []string{}
	args := []interface{}{}
	if req.Name != nil {
		sets = append(sets, "name=?")
		args = append(args, *req.Name)
	}
	if req.Bio != nil {
		sets = append(sets, "bio=?")
		args = append(args, *req.Bio)
	}
	if req.Avatar != nil {
		sets = append(sets, "avatar=?")
		args = append(args, *req.Avatar)
	}
	if req.Password != nil && strings.TrimSpace(*req.Password) != "" {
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
	db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", userID).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.LastSeen, &user.CreatedAt)
	jsonResponse(w, 200, user)
}

func handleGetUser(w http.ResponseWriter, r *http.Request) {
	id := strings.TrimPrefix(r.URL.Path, "/api/users/")
	id = strings.Split(id, "?")[0]
	var user User
	err := db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", id).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.LastSeen, &user.CreatedAt)
	if err != nil {
		jsonError(w, 404, "USER_NOT_FOUND", "user not found")
		return
	}
	jsonResponse(w, 200, user)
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
