package main

import (
	"context"
	crand "crypto/rand"
	"encoding/hex"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"
)

func main() {
	if s := os.Getenv("JWT_SECRET"); s != "" {
		jwtSecret = []byte(s)
		log.Println("[Config] JWT_SECRET loaded from environment")
	} else if data, err := os.ReadFile(".momotalk_secret"); err == nil && len(data) > 0 {
		jwtSecret = data
		log.Println("[Config] JWT_SECRET loaded from .momotalk_secret")
	} else {
		buf := make([]byte, 32)
		if _, err := crand.Read(buf); err != nil {
			log.Fatalf("[Config] failed to generate JWT_SECRET: %v", err)
		}
		jwtSecret = []byte(hex.EncodeToString(buf))
		if err := os.WriteFile(".momotalk_secret", jwtSecret, 0600); err != nil {
			log.Printf("[Config] warning: failed to persist JWT_SECRET: %v", err)
		} else {
			log.Println("[Config] JWT_SECRET auto-generated (persisted to .momotalk_secret)")
		}
	}

	if o := os.Getenv("CORS_ORIGIN"); o != "" {
		corsOrigin = o
		log.Printf("[Config] CORS_ORIGIN = %s", corsOrigin)
	}

	if c := os.Getenv("BCRYPT_COST"); c != "" {
		if v, err := fmt.Sscanf(c, "%d", &bcryptCost); err != nil || v != 1 || bcryptCost < 4 || bcryptCost > 20 {
			bcryptCost = 12
			log.Printf("[Config] BCRYPT_COST invalid, using default 12")
		} else {
			log.Printf("[Config] BCRYPT_COST = %d", bcryptCost)
		}
	}

	initDB()
	defer db.Close()
	ensureAdminUser()
	go hub.run()

	mux := http.NewServeMux()

	mux.HandleFunc("/api/system/config", cors(logRequest(handleSystemConfig)))
	mux.HandleFunc("/api/system/capabilities", cors(logRequest(handleSystemCapabilities)))

	mux.HandleFunc("/api/auth/register", cors(logRequest(rateLimit(handleRegister))))
	mux.HandleFunc("/api/auth/login", cors(logRequest(rateLimit(handleLogin))))
	mux.HandleFunc("/api/auth/me", cors(logRequest(authenticate(handleGetMe))))
	mux.HandleFunc("/api/auth/profile", cors(logRequest(authenticate(handleUpdateProfile))))

	mux.HandleFunc("/api/users/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/users/")
		parts := strings.Split(path, "/")
		if len(parts) >= 2 && parts[1] == "posts" {
			handleGetUserPosts(w, r)
		} else {
			handleGetUser(w, r)
		}
	}))))

	mux.HandleFunc("/api/friends/add", cors(logRequest(authenticate(handleAddFriend))))
	mux.HandleFunc("/api/friends/list", cors(logRequest(authenticate(handleFriendList))))
	mux.HandleFunc("/api/follow", cors(logRequest(authenticate(handleFollow))))
	mux.HandleFunc("/api/follow/", cors(logRequest(authenticate(handleUnfollow))))
	mux.HandleFunc("/api/following", cors(logRequest(authenticate(handleGetFollowing))))

	mux.HandleFunc("/api/friends/request", cors(logRequest(authenticate(handleFriendRequestAdd))))
	mux.HandleFunc("/api/friends/accept", cors(logRequest(authenticate(handleFriendRequestAccept))))
	mux.HandleFunc("/api/friends/reject", cors(logRequest(authenticate(handleFriendRequestReject))))
	mux.HandleFunc("/api/friends/requests", cors(logRequest(authenticate(handleFriendRequestList))))

	mux.HandleFunc("/api/conversations", cors(logRequest(authenticate(handleGetConversations))))
	mux.HandleFunc("/api/conversations/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == "PATCH" {
			handleUpdateConversation(w, r)
		} else {
			handleGetConversation(w, r)
		}
	}))))

	mux.HandleFunc("/api/messages", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == "POST" {
			handleSendMessage(w, r)
		}
	}))))
	mux.HandleFunc("/api/messages/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/messages/")
		if strings.HasSuffix(path, "/revoke") {
			handleRevokeMessage(w, r)
		} else if strings.HasSuffix(path, "/edit") {
			handleEditMessage(w, r)
		} else if r.Method == "DELETE" {
			handleDeleteMessage(w, r)
		} else {
			handleGetMessages(w, r)
		}
	}))))

	mux.HandleFunc("/api/groups/create", cors(logRequest(authenticate(handleCreateGroup))))
	mux.HandleFunc("/api/groups/join", cors(logRequest(authenticate(handleJoinGroup))))
	mux.HandleFunc("/api/groups/leave", cors(logRequest(authenticate(handleLeaveGroup))))
	mux.HandleFunc("/api/groups/destroy", cors(logRequest(authenticate(handleDestroyGroup))))
	mux.HandleFunc("/api/groups/kick", cors(logRequest(authenticate(handleKickMember))))
	mux.HandleFunc("/api/groups/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/groups/")
		parts := strings.Split(path, "/")
		if len(parts) >= 2 && parts[1] == "members" {
			handleGetGroupMembers(w, r)
		} else if len(parts) >= 2 && parts[1] == "announcement" {
			handleUpdateAnnouncement(w, r)
		} else if len(parts) >= 2 && parts[1] == "role" {
			handleChangeMemberRole(w, r)
		} else {
			handleGetGroupInfo(w, r)
		}
	}))))

	mux.HandleFunc("/api/upload", cors(logRequest(authenticate(handleUpload))))
	mux.Handle("/uploads/", http.StripPrefix("/uploads/", http.FileServer(http.Dir("uploads"))))

	mux.HandleFunc("/api/posts", cors(logRequest(authenticate(handleCreatePost))))
	mux.HandleFunc("/api/timeline", cors(logRequest(authenticate(handleGetTimeline))))
	mux.HandleFunc("/api/posts/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/posts/")
		if r.Method == "DELETE" {
			handleDeletePost(w, r)
		} else if strings.HasSuffix(path, "/like") {
			handleLikePost(w, r)
		} else if strings.HasSuffix(path, "/comments") {
			handlePostComments(w, r)
		}
	}))))

	mux.HandleFunc("/api/search", cors(logRequest(authenticate(handleSearch))))

	mux.HandleFunc("/api/admin/stats", cors(logRequest(adminOnly(handleAdminStats))))
	mux.HandleFunc("/api/admin/users", cors(logRequest(adminOnly(handleAdminUsers))))
	mux.HandleFunc("/api/admin/users/", cors(logRequest(adminOnly(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/admin/users/")
		parts := strings.Split(path, "/")
		if len(parts) >= 2 && parts[1] == "role" {
			handleAdminRoleChange(w, r)
		} else if len(parts) >= 2 && (parts[1] == "ban" || parts[1] == "unban") {
			handleAdminBan(w, r)
		}
	}))))
	mux.HandleFunc("/api/admin/sessions", cors(logRequest(adminOnly(handleAdminSessions))))
	mux.HandleFunc("/api/admin/sessions/", cors(logRequest(adminOnly(handleAdminSessionsKick))))

	mux.HandleFunc("/api/sessions", cors(logRequest(authenticate(handleSessionsList))))
	mux.HandleFunc("/api/sessions/", cors(logRequest(authenticate(handleSessionsKick))))

	mux.HandleFunc("/ws", handleWebSocket)
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Upgrade") == "websocket" {
			handleWebSocket(w, r)
		} else {
			http.NotFound(w, r)
		}
	})

	port := "3000"
	if p := os.Getenv("PORT"); p != "" {
		port = p
	}

	srv := &http.Server{
		Addr:              "0.0.0.0:" + port,
		Handler:           mux,
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	tlsCert := os.Getenv("TLS_CERT")
	tlsKey := os.Getenv("TLS_KEY")

	go func() {
		log.Printf("[Server] MoMoTalk Engine v2.0 starting on :%s", port)
		var err error
		if tlsCert != "" && tlsKey != "" {
			log.Printf("[Server] TLS enabled (cert=%s)", tlsCert)
			err = srv.ListenAndServeTLS(tlsCert, tlsKey)
		} else {
			err = srv.ListenAndServe()
		}
		if err != nil && err != http.ErrServerClosed {
			log.Fatalf("[Server] Fatal: %v", err)
		}
	}()

	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit
	log.Println("[Server] shutting down...")

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		log.Printf("[Server] shutdown error: %v", err)
	}
	log.Println("[Server] stopped")
}
