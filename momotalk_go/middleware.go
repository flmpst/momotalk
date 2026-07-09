package main

import (
	"context"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

type contextKey string

const userKey contextKey = "user"

func authenticate(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		authHeader := r.Header.Get("Authorization")
		if authHeader == "" || !strings.HasPrefix(authHeader, "Bearer ") {
			jsonError(w, 401, "UNAUTHORIZED", "missing or invalid authorization header")
			return
		}
		tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
		token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
			return jwtSecret, nil
		})
		if err != nil || !token.Valid {
			jsonError(w, 401, "INVALID_TOKEN", "token expired or invalid")
			return
		}
		claims, ok := token.Claims.(jwt.MapClaims)
		if !ok {
			jsonError(w, 401, "INVALID_TOKEN", "invalid token claims")
			return
		}
		userID, _ := claims["userId"].(string)
		if userID == "" {
			jsonError(w, 401, "INVALID_TOKEN", "token missing userId")
			return
		}
		tokenVersion, _ := claims["tokenVersion"].(float64)
		if tokenVersion > 0 {
			var currentVersion int
			db.QueryRow("SELECT COALESCE(token_version,0) FROM users WHERE id=?", userID).Scan(&currentVersion)
			if int(tokenVersion) != currentVersion {
				jsonError(w, 401, "TOKEN_REVOKED", "token has been revoked")
				return
			}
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

var authLimiter = newRateLimiter(5, 10)

func bodyLimit(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if r.Body != nil {
			r.Body = http.MaxBytesReader(w, r.Body, maxJSONBodySize)
		}
		next(w, r)
	}
}

func rateLimit(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ip := r.RemoteAddr
		if idx := strings.LastIndex(ip, ":"); idx != -1 {
			ip = ip[:idx]
		}
		key := ip + ":" + r.URL.Path
		if !authLimiter.allow(key) {
			jsonError(w, 429, "RATE_LIMITED", "too many requests, try again later")
			return
		}
		next(w, r)
	}
}
