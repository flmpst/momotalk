package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"mime"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

type contextKey string

const userKey contextKey = "user"

func parseAndVerifyToken(tokenStr string) (userID string, errCode string, errMsg string) {
	token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, fmt.Errorf("unexpected signing method: %v", t.Header["alg"])
		}
		return jwtSecret, nil
	}, jwt.WithValidMethods([]string{jwt.SigningMethodHS256.Alg()}))
	if err != nil || !token.Valid {
		return "", "INVALID_TOKEN", "token expired or invalid"
	}
	claims, ok := token.Claims.(jwt.MapClaims)
	if !ok {
		return "", "INVALID_TOKEN", "invalid token claims"
	}
	userID, _ = claims["userId"].(string)
	if userID == "" {
		return "", "INVALID_TOKEN", "token missing userId"
	}
	tokenVersion, hasVersion := claims["tokenVersion"].(float64)
	if !hasVersion {
		return "", "INVALID_TOKEN", "token missing tokenVersion"
	}
	var currentVersion int
	err = db.QueryRow("SELECT COALESCE(token_version,0) FROM users WHERE id=?", userID).Scan(&currentVersion)
	if err != nil {
		if err == sql.ErrNoRows {
			return "", "INVALID_TOKEN", "user not found"
		}
		return "", "INTERNAL_ERROR", "failed to verify token"
	}
	if int(tokenVersion) != currentVersion {
		return "", "TOKEN_REVOKED", "token has been revoked"
	}
	return userID, "", ""
}

func authenticate(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		authHeader := r.Header.Get("Authorization")
		if authHeader == "" || !strings.HasPrefix(authHeader, "Bearer ") {
			jsonError(w, 401, "UNAUTHORIZED", "missing or invalid authorization header")
			return
		}
		tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
		userID, errCode, errMsg := parseAndVerifyToken(tokenStr)
		if errCode != "" {
			status := 401
			if errCode == "INTERNAL_ERROR" {
				status = 500
			}
			jsonError(w, status, errCode, errMsg)
			return
		}
		ctx := context.WithValue(r.Context(), userKey, userID)
		next(w, r.WithContext(ctx))
	}
}

func addCORSHeaders(w http.ResponseWriter, r *http.Request) bool {
	origin := r.Header.Get("Origin")
	allowedOrigin := corsOrigin
	if allowedOrigin == "" && origin != "" {
		allowedOrigin = origin
	}
	if allowedOrigin != "" {
		w.Header().Set("Access-Control-Allow-Origin", allowedOrigin)
		w.Header().Set("Vary", "Origin")
	}
	w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Requested-With")
	if corsOrigin != "" {
		w.Header().Set("Access-Control-Allow-Credentials", "true")
	}
	if r.Method == "OPTIONS" {
		w.WriteHeader(204)
		return true
	}
	return false
}

func cors(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if addCORSHeaders(w, r) {
			return
		}
		next(w, r)
	}
}

func corsHandler(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if addCORSHeaders(w, r) {
			return
		}
		next.ServeHTTP(w, r)
	})
}

func isSafeInlineMIME(contentType string) bool {
	ct := strings.ToLower(strings.TrimSpace(strings.Split(contentType, ";")[0]))
	switch ct {
	case "image/jpeg", "image/png", "image/gif", "image/webp":
		return true
	}
	return strings.HasPrefix(ct, "video/") || strings.HasPrefix(ct, "audio/")
}

func serveUploads(dir string) http.Handler {
	absDir, _ := filepath.Abs(dir)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet && r.Method != http.MethodHead {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		cleanRel := filepath.Clean("/" + r.URL.Path)
		if cleanRel == "/" || strings.Contains(cleanRel, "..") {
			http.NotFound(w, r)
			return
		}
		fullPath := filepath.Join(absDir, strings.TrimPrefix(cleanRel, "/"))
		if !strings.HasPrefix(fullPath, absDir+string(filepath.Separator)) {
			http.NotFound(w, r)
			return
		}
		info, err := os.Stat(fullPath)
		if err != nil || info.IsDir() {
			http.NotFound(w, r)
			return
		}

		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Content-Security-Policy", "default-src 'none'; sandbox")

		ext := strings.ToLower(filepath.Ext(fullPath))
		ct := mime.TypeByExtension(ext)
		if !isSafeInlineMIME(ct) {
			w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=%q", filepath.Base(fullPath)))
		}
		http.ServeFile(w, r, fullPath)
	})
}

func logRequest(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		wrapped := &responseWriter{ResponseWriter: w, statusCode: 200}
		next(wrapped, r)
		duration := time.Since(start)
		userID := getUserID(r)
		if userID == "" {
			userID = "-"
		}
		log.Printf("[HTTP] %s %s %d %v user=%s", r.Method, r.URL.Path, wrapped.statusCode, duration, userID)
	}
}

type responseWriter struct {
	http.ResponseWriter
	statusCode int
}

func (rw *responseWriter) WriteHeader(code int) {
	rw.statusCode = code
	rw.ResponseWriter.WriteHeader(code)
}

func checkWebSocketOrigin(r *http.Request) bool {
	origin := r.Header.Get("Origin")
	if origin == "" {
		return true
	}
	if corsOrigin == "" || corsOrigin == "*" {
		return true
	}
	return origin == corsOrigin
}

type rateLimiter struct {
	mu       sync.Mutex
	visitors map[string]*rateEntry
	rate     int
	burst    int
}

type rateEntry struct {
	tokens int
	last   time.Time
}

func newRateLimiter(rate, burst int) *rateLimiter {
	rl := &rateLimiter{
		visitors: make(map[string]*rateEntry),
		rate:     rate,
		burst:    burst,
	}
	go rl.startCleanup()
	return rl
}

func (rl *rateLimiter) startCleanup() {
	ticker := time.NewTicker(5 * time.Minute)
	defer ticker.Stop()
	for range ticker.C {
		rl.mu.Lock()
		now := time.Now()
		for key, e := range rl.visitors {
			if now.Sub(e.last) > 10*time.Minute {
				delete(rl.visitors, key)
			}
		}
		rl.mu.Unlock()
	}
}

func (rl *rateLimiter) allow(key string) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()
	now := time.Now()
	e, ok := rl.visitors[key]
	if !ok {
		rl.visitors[key] = &rateEntry{tokens: rl.burst - 1, last: now}
		return true
	}
	elapsed := now.Sub(e.last)
	e.tokens += int(elapsed.Seconds()) * rl.rate
	if e.tokens > rl.burst {
		e.tokens = rl.burst
	}
	e.last = now
	if e.tokens > 0 {
		e.tokens--
		return true
	}
	return false
}

var (
	authLimiter = newRateLimiter(5, 10)
	apiLimiter  = newRateLimiter(30, 60)
)

func bodyLimit(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if r.Body != nil {
			r.Body = http.MaxBytesReader(w, r.Body, maxJSONBodySize)
		}
		next(w, r)
	}
}

func clientIP(r *http.Request) string {
	ip := r.RemoteAddr
	if idx := strings.LastIndex(ip, ":"); idx != -1 {
		ip = ip[:idx]
	}
	return ip
}

func rateLimit(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		key := clientIP(r) + ":" + r.URL.Path
		if !authLimiter.allow(key) {
			jsonError(w, 429, "RATE_LIMITED", "too many requests, try again later")
			return
		}
		next(w, r)
	}
}

func apiRateLimit(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		key := getUserID(r)
		if key == "" {
			key = clientIP(r)
		}
		if !apiLimiter.allow(key) {
			jsonError(w, 429, "RATE_LIMITED", "too many requests, try again later")
			return
		}
		next(w, r)
	}
}
