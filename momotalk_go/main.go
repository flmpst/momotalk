package main

import (
	"context"
	crand "crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"math/rand/v2"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/gorilla/websocket"
	_ "github.com/mattn/go-sqlite3"
	"golang.org/x/crypto/bcrypt"
)

// 默认 JWT 密钥，可通过环境变量 JWT_SECRET 覆盖
const defaultJWTSecret = "Kivotos_Secret_2026"

// 业务常量
const (
	maxUploadSize    = 32 << 20 // 32MB
	revokeTimeLimit  = 30 * time.Minute
	defaultPageLimit = 30
	maxSearchLimit   = 50
	bcryptCost       = 10
)

var (
	db        *sql.DB
	jwtSecret []byte
)

// ========== 数据模型 ==========

// User 用户模型
type User struct {
	ID         string `json:"id"`
	Name       string `json:"name"`
	Password   string `json:"-"`                // 不序列化密码
	FriendCode string `json:"friendCode"`       // 6位邀请码
	Avatar     string `json:"avatar,omitempty"`
	Bio        string `json:"bio,omitempty"`
	LastSeen   string `json:"lastSeen,omitempty"` // 最后在线时间
	CreatedAt  string `json:"createdAt,omitempty"`
}

// Peer 对等用户信息（用于会话、消息中的发送者等）
type Peer struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar"`
}

// Conversation 会话模型
type Conversation struct {
	ID          string       `json:"id"`          // 会话 ID（私聊: userA_userB, 群聊: groupId）
	Type        string       `json:"type"`        // PRIVATE 或 GROUP
	Peer        *Peer        `json:"peer,omitempty"`
	LastMessage *LastMessage `json:"lastMessage,omitempty"`
	UnreadCount int          `json:"unreadCount"`
	UpdatedAt   string       `json:"updatedAt"`
}

// LastMessage 最后一条消息摘要
type LastMessage struct {
	Content   string `json:"content"`
	SenderID  string `json:"senderId"`
	CreatedAt string `json:"createdAt"`
}

// Message 消息模型
type Message struct {
	ID             string      `json:"id"`
	ConversationID string      `json:"conversationId"`
	SenderID       string      `json:"senderId"`
	Content        string      `json:"content"`
	MessageType    string      `json:"messageType"` // TEXT, IMAGE, VIDEO, FILE, VOICE, SYSTEM
	Meta           interface{} `json:"meta"`         // JSON 对象，如图片尺寸、文件大小等
	ReplyToID      string      `json:"replyToId,omitempty"`
	EditedAt       string      `json:"editedAt,omitempty"`
	DeletedAt      string      `json:"deletedAt,omitempty"` // 软删除时间
	CreatedAt      string      `json:"createdAt"`
	Sender         *Peer       `json:"sender,omitempty"`
}

// Post 帖子模型（Timeline）
type Post struct {
	ID            string   `json:"id"`
	UserID        string   `json:"userId"`
	UserName      string   `json:"userName"`
	Avatar        string   `json:"avatar"`
	Content       string   `json:"content"`
	Images        []string `json:"images"`
	Video         string   `json:"video"`
	Channel       string   `json:"channel"` // PUBLIC, FRIENDS, USER:xxx, GROUP:xxx
	ReplyToPostID string   `json:"replyToPostId,omitempty"`
	LikesCount    int      `json:"likesCount"`
	CommentsCount int      `json:"commentsCount"`
	Liked         bool     `json:"liked"`
	EditedAt      string   `json:"editedAt,omitempty"`
	CreatedAt     string   `json:"createdAt"`
}

// Comment 评论模型
type Comment struct {
	ID               string `json:"id"`
	UserID           string `json:"userId"`
	UserName         string `json:"userName"`
	Avatar           string `json:"avatar"`
	Content          string `json:"content"`
	ReplyToCommentID string `json:"replyToCommentId,omitempty"` // 回复某条评论
	CreatedAt        string `json:"createdAt"`
}

// UploadResult 上传结果
type UploadResult struct {
	URL    string `json:"url"`
	Name   string `json:"name"`
	MIME   string `json:"mime"`
	Size   int64  `json:"size"`
	SHA256 string `json:"sha256"` // 用于秒传和缓存
}

// APIResponse 统一 API 响应格式
type APIResponse struct {
	Success bool         `json:"success"`
	Data    interface{}  `json:"data,omitempty"`
	Error   *ErrorBody   `json:"error,omitempty"`
}

// ErrorBody 错误信息
type ErrorBody struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// ========== WebSocket Hub ==========
// WebSocket 中心管理器，负责管理所有客户端连接
// 采用 Hub 模式：所有消息通过 Hub 分发，避免直接广播
// 支持：用户上线/下线通知、消息推送、离线消息队列
// 管理所有 WebSocket 连接，处理消息广播和用户上下线

// WSClient 单个 WebSocket 客户端连接
type WSClient struct {
	conn   *websocket.Conn
	userID string
	send   chan []byte // 待发送消息队列
}

// WSHub WebSocket 中心管理器
type WSHub struct {
	clients    map[string]*WSClient // userID -> client
	broadcast  chan []byte           // 全局广播队列
	register   chan *WSClient        // 注册队列
	unregister chan *WSClient        // 注销队列
	mu         sync.RWMutex         // 保护 clients map
}

var hub = &WSHub{
	clients:    make(map[string]*WSClient),
	broadcast:  make(chan []byte, 256),
	register:   make(chan *WSClient),
	unregister: make(chan *WSClient),
}

// run 启动 Hub 主循环，处理注册、注销和广播
func (h *WSHub) run() {
	for {
		select {
		case client := <-h.register:
			h.mu.Lock()
			h.clients[client.userID] = client
			h.mu.Unlock()
			if client.userID != "" {
				notifyFriendsStatus(client.userID, true)
			}
			log.Printf("🔌 用户 %s 上线", client.userID)
		case client := <-h.unregister:
			userID := client.userID
			h.mu.Lock()
			if _, ok := h.clients[userID]; ok {
				delete(h.clients, userID)
				close(client.send)
			}
			h.mu.Unlock()
			if userID != "" {
				notifyFriendsStatus(userID, false)
			}
		case message := <-h.broadcast:
			h.mu.RLock()
			var dead []*WSClient
			for _, client := range h.clients {
				select {
				case client.send <- message:
				default:
					dead = append(dead, client)
				}
			}
			h.mu.RUnlock()
			if len(dead) > 0 {
				h.mu.Lock()
				for _, client := range dead {
					if _, ok := h.clients[client.userID]; ok {
						delete(h.clients, client.userID)
						close(client.send)
					}
				}
				h.mu.Unlock()
			}
		}
	}
}

// sendToUser 向指定用户发送消息，如果用户不在线则静默丢弃
func (h *WSHub) sendToUser(userID string, payload []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	if client, ok := h.clients[userID]; ok {
		select {
		case client.send <- payload:
		default:
		}
	}
}

// broadcastAll 广播消息给所有在线用户
func (h *WSHub) broadcastAll(payload []byte) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	for _, client := range h.clients {
		select {
		case client.send <- payload:
		default:
		}
	}
}

// wsEvent 构造 WebSocket 事件消息 {event, data}
func wsEvent(event string, data interface{}) []byte {
	b, _ := json.Marshal(map[string]interface{}{"event": event, "data": data})
	return b
}

// notifyFriendsStatus 通知用户的所有好友上线/离线状态
func notifyFriendsStatus(userID string, online bool) {
	rows, err := db.Query("SELECT friend_id FROM contacts WHERE owner_id=?", userID)
	if err != nil {
		return
	}
	defer rows.Close()
	payload := wsEvent("user_status", map[string]interface{}{
		"userId": userID,
		"online": online,
	})
	for rows.Next() {
		var friendID string
		rows.Scan(&friendID)
		hub.sendToUser(friendID, payload)
	}
}

// ========== 数据库 ==========
// SQLite 数据库初始化，使用 WAL 模式提高并发性能
// 包含以下表：users, contacts, messages, groups, posts 等

// initDB 初始化 SQLite 数据库，创建所有表和索引
func initDB() {
	var err error
	db, err = sql.Open("sqlite3", "./momotalk.db?_journal_mode=WAL")
	if err != nil {
		log.Fatal(err)
	}

	schema := `
	CREATE TABLE IF NOT EXISTS users (
		id TEXT PRIMARY KEY,
		name TEXT UNIQUE NOT NULL,
		password TEXT NOT NULL,
		friend_code TEXT UNIQUE NOT NULL,
		avatar TEXT DEFAULT '',
		bio TEXT DEFAULT '',
		last_seen DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE TABLE IF NOT EXISTS contacts (
		id TEXT PRIMARY KEY,
		owner_id TEXT NOT NULL,
		friend_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		UNIQUE(owner_id, friend_id),
		FOREIGN KEY (owner_id) REFERENCES users(id),
		FOREIGN KEY (friend_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS friend_requests (
		id TEXT PRIMARY KEY,
		from_user_id TEXT NOT NULL,
		to_user_id TEXT NOT NULL,
		status TEXT DEFAULT 'pending',
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (from_user_id) REFERENCES users(id),
		FOREIGN KEY (to_user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS follows (
		follower_id TEXT NOT NULL,
		following_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(follower_id, following_id),
		FOREIGN KEY (follower_id) REFERENCES users(id),
		FOREIGN KEY (following_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS conversations (
		id TEXT NOT NULL,
		type TEXT NOT NULL,
		user_id TEXT NOT NULL,
		last_msg_content TEXT,
		last_msg_time DATETIME,
		unread_count INTEGER DEFAULT 0,
		muted INTEGER DEFAULT 0,
		pinned INTEGER DEFAULT 0,
		archived INTEGER DEFAULT 0,
		updated_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(id, user_id),
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS messages (
		id TEXT PRIMARY KEY,
		conversation_id TEXT NOT NULL,
		sender_id TEXT NOT NULL,
		content TEXT NOT NULL,
		message_type TEXT DEFAULT 'TEXT',
		meta TEXT DEFAULT '{}',
		reply_to_id TEXT,
		edited_at DATETIME,
		deleted_at DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (conversation_id) REFERENCES conversations(id),
		FOREIGN KEY (sender_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS groups_table (
		id TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		announcement TEXT DEFAULT '',
		avatar TEXT DEFAULT '',
		group_code TEXT UNIQUE NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE TABLE IF NOT EXISTS group_members (
		group_id TEXT NOT NULL,
		user_id TEXT NOT NULL,
		role TEXT DEFAULT 'MEMBER',
		joined_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(group_id, user_id),
		FOREIGN KEY (group_id) REFERENCES groups_table(id) ON DELETE CASCADE,
		FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
	);

	CREATE TABLE IF NOT EXISTS posts (
		id TEXT PRIMARY KEY,
		user_id TEXT NOT NULL,
		content TEXT,
		images TEXT DEFAULT '[]',
		video TEXT DEFAULT '',
		channel TEXT DEFAULT 'PUBLIC',
		reply_to_post_id TEXT,
		likes_count INTEGER DEFAULT 0,
		comments_count INTEGER DEFAULT 0,
		edited_at DATETIME,
		deleted_at DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS post_likes (
		user_id TEXT NOT NULL,
		post_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(user_id, post_id),
		FOREIGN KEY (user_id) REFERENCES users(id),
		FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE
	);

	CREATE TABLE IF NOT EXISTS post_comments (
		id TEXT PRIMARY KEY,
		post_id TEXT NOT NULL,
		user_id TEXT NOT NULL,
		content TEXT NOT NULL,
		reply_to_comment_id TEXT,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE,
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS offline_messages (
		id TEXT PRIMARY KEY,
		receiver_id TEXT NOT NULL,
		payload TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE INDEX IF NOT EXISTS idx_messages_conversation ON messages(conversation_id, created_at);
	CREATE INDEX IF NOT EXISTS idx_conversations_user ON conversations(user_id, updated_at);
	CREATE INDEX IF NOT EXISTS idx_posts_user ON posts(user_id, created_at DESC);
	CREATE INDEX IF NOT EXISTS idx_posts_channel ON posts(channel, created_at DESC);
	CREATE INDEX IF NOT EXISTS idx_post_comments_post ON post_comments(post_id, created_at);
	CREATE INDEX IF NOT EXISTS idx_follows_follower ON follows(follower_id);
	CREATE INDEX IF NOT EXISTS idx_follows_following ON follows(following_id);
	CREATE INDEX IF NOT EXISTS idx_friend_requests_to ON friend_requests(to_user_id, status);
	CREATE INDEX IF NOT EXISTS idx_offline_receiver ON offline_messages(receiver_id, created_at);
	`

	_, err = db.Exec(schema)
	if err != nil {
		log.Fatal("Database schema error:", err)
	}
	log.Println("✅ 数据库初始化完成")
}

// genID 生成 32 位随机十六进制 ID
func genID() string {
	b := make([]byte, 16)
	crand.Read(b)
	return hex.EncodeToString(b)
}

// genFriendCode 生成 6 位好友邀请码（大写字母+数字）
func genFriendCode() string {
	const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	b := make([]byte, 6)
	for i := range b {
		b[i] = chars[rand.IntN(len(chars))]
	}
	return string(b)
}

// genGroupCode 生成群组邀请码（GROUP-XXXXXX 格式）
// 用于用户通过邀请码加入群组
func genGroupCode() string {
	const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	b := make([]byte, 6)
	for i := range b {
		b[i] = chars[rand.IntN(len(chars))]
	}
	return "GROUP-" + string(b)
}

// ========== 认证中间件 ==========
// JWT 认证中间件，从 Authorization header 提取并验证 token
// token 有效期 30 天，包含 userId claim

type contextKey string

const userKey contextKey = "user"

// authenticate JWT 认证中间件，从 Authorization header 提取用户 ID
func authenticate(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		authHeader := r.Header.Get("Authorization")
		if authHeader == "" || !strings.HasPrefix(authHeader, "Bearer ") {
			jsonError(w, 401, "UNAUTHORIZED", "未提供认证令牌")
			return
		}
		tokenStr := strings.TrimPrefix(authHeader, "Bearer ")
		token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
			return jwtSecret, nil
		})
		if err != nil || !token.Valid {
			jsonError(w, 401, "INVALID_TOKEN", "令牌无效或已过期")
			return
		}
		claims := token.Claims.(jwt.MapClaims)
		userID, _ := claims["userId"].(string)
		ctx := context.WithValue(r.Context(), userKey, userID)
		next(w, r.WithContext(ctx))
	}
}

// getUserID 从请求上下文获取当前用户 ID
func getUserID(r *http.Request) string {
	if v := r.Context().Value(userKey); v != nil {
		return v.(string)
	}
	return ""
}

// ========== 通用工具函数 ==========

// jsonResponse 返回统一格式的成功响应 {success: true, data: ...}
func jsonResponse(w http.ResponseWriter, status int, data interface{}) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(APIResponse{Success: true, Data: data})
}

func jsonError(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(APIResponse{Success: false, Error: &ErrorBody{Code: code, Message: msg}})
}

func dbExec(query string, args ...interface{}) {
	_, err := db.Exec(query, args...)
	if err != nil {
		log.Printf("[DB] exec error: %v | query: %s", err, query)
	}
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

func decodeJSON(r *http.Request, v interface{}) error {
	return json.NewDecoder(r.Body).Decode(v)
}

func nullStr(s string) interface{} {
	if s == "" {
		return nil
	}
	return s
}

// boolToInt 将 bool 转换为 SQLite 的 INTEGER（0/1）
func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

// extractPeerID 从会话 ID 中提取对方用户 ID
// 私聊会话 ID 格式：userA_userB（按字母序排列）
// 群组会话 ID 就是群组 ID
func extractPeerID(convID, userID string) string {
	parts := strings.Split(convID, "_")
	if len(parts) == 2 {
		if parts[0] == userID {
			return parts[1]
		}
		return parts[0]
	}
	return convID // 群组会话
}

// updateConversation 更新会话的最后消息和未读数
func updateConversation(convID, userID, content, now string, incrUnread bool) {
	if incrUnread {
		dbExec("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=?, unread_count=unread_count+1 WHERE id=? AND user_id=?",
			content, now, now, convID, userID)
	} else {
		dbExec("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=? WHERE id=? AND user_id=?",
			content, now, now, convID, userID)
	}
}

// ensureConversation 确保用户有会话记录，没有则创建
func ensureConversation(userID, convType, convID string) {
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM conversations WHERE id=? AND user_id=?", convID, userID).Scan(&cnt)
	if cnt == 0 {
		dbExec("INSERT INTO conversations (id, type, user_id) VALUES (?, ?, ?)", convID, convType, userID)
	}
}

func getPeer(userID string) *Peer {
	var p Peer
	db.QueryRow("SELECT id, name, COALESCE(avatar,'') FROM users WHERE id=?", userID).
		Scan(&p.ID, &p.Name, &p.Avatar)
	return &p
}

// ========== Auth ==========

func handleRegister(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Name == "" || req.Password == "" {
		jsonError(w, 400, "INVALID_PARAMS", "用户名和密码不能为空")
		return
	}
	hashed, _ := bcrypt.GenerateFromPassword([]byte(req.Password), 10)
	id := genID()
	friendCode := genFriendCode()
	_, err := db.Exec("INSERT INTO users (id, name, password, friend_code) VALUES (?, ?, ?, ?)",
		id, req.Name, string(hashed), friendCode)
	if err != nil {
		jsonError(w, 409, "USER_EXISTS", "用户名已存在")
		return
	}
	log.Printf("🆕 新用户: %s", req.Name)
	log.Printf("[Auth] 注册成功: %s", req.Name)
	jsonResponse(w, 200, map[string]string{"id": id, "name": req.Name, "friendCode": friendCode})
}

func handleLogin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	var user User
	err := db.QueryRow("SELECT id, name, password, friend_code FROM users WHERE name=?", req.Name).
		Scan(&user.ID, &user.Name, &user.Password, &user.FriendCode)
	if err != nil || bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(req.Password)) != nil {
		jsonError(w, 401, "AUTH_FAILED", "用户名或密码错误")
		return
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId": user.ID, "exp": time.Now().Add(30 * 24 * time.Hour).Unix(),
	})
	tokenStr, _ := token.SignedString(jwtSecret)
	log.Printf("🔑 用户登录: %s", user.Name)
	log.Printf("[Auth] 登录成功: %s", user.Name)
	jsonResponse(w, 200, map[string]string{"id": user.ID, "name": user.Name, "token": tokenStr, "friendCode": user.FriendCode})
}

func handleGetMe(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var user User
	err := db.QueryRow("SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code, COALESCE(last_seen,''), COALESCE(created_at,'') FROM users WHERE id=?", userID).
		Scan(&user.ID, &user.Name, &user.Avatar, &user.Bio, &user.FriendCode, &user.LastSeen, &user.CreatedAt)
	if err != nil {
		jsonError(w, 404, "USER_NOT_FOUND", "用户不存在")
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
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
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
		hashed, _ := bcrypt.GenerateFromPassword([]byte(*req.Password), 10)
		sets = append(sets, "password=?")
		args = append(args, string(hashed))
	}
	if len(sets) == 0 {
		jsonError(w, 400, "NO_CHANGES", "没有修改")
		return
	}
	args = append(args, userID)
	db.Exec("UPDATE users SET "+strings.Join(sets, ", ")+" WHERE id=?", args...)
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
		jsonError(w, 404, "USER_NOT_FOUND", "用户不存在")
		return
	}
	jsonResponse(w, 200, user)
}

// ========== Social ==========

func handleAddFriend(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		FriendCode string `json:"friendCode"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	var target User
	err := db.QueryRow("SELECT id, name FROM users WHERE friend_code=?", req.FriendCode).Scan(&target.ID, &target.Name)
	if err != nil || target.ID == userID {
		jsonError(w, 404, "INVALID_CODE", "邀请码无效")
		return
	}
	dbExec("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), userID, target.ID)
	// 创建双方会话
	findOrCreateConversation(userID, "PRIVATE", target.ID)
	findOrCreateConversation(target.ID, "PRIVATE", userID)
	log.Printf("[Social] 添加好友: %s -> %s", userID, target.ID)
	jsonResponse(w, 200, map[string]interface{}{"friend": map[string]string{"name": target.Name, "id": target.ID}})
}

func handleFriendList(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,''), u.friend_code
		FROM contacts c JOIN users u ON c.friend_id = u.id WHERE c.owner_id = ?`, userID)
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", err.Error())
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
		jsonError(w, 400, "INVALID_PARAMS", "无效参数")
		return
	}
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM users WHERE id=?", req.FollowingID).Scan(&cnt)
	if cnt == 0 {
		jsonError(w, 404, "USER_NOT_FOUND", "用户不存在")
		return
	}
	db.QueryRow("SELECT COUNT(*) FROM follows WHERE follower_id=? AND following_id=?", userID, req.FollowingID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "ALREADY_FOLLOWING", "已经关注")
		return
	}
	log.Printf("[Social] 关注: %s -> %s", userID, req.FollowingID)
	dbExec("INSERT INTO follows (follower_id, following_id) VALUES (?, ?)", userID, req.FollowingID)
	jsonResponse(w, 200, nil)
}

func handleUnfollow(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	followingID := strings.TrimPrefix(r.URL.Path, "/api/follow/")
	dbExec("DELETE FROM follows WHERE follower_id=? AND following_id=?", userID, followingID)
	jsonResponse(w, 200, nil)
}

func handleGetFollowing(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, _ := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,'')
		FROM follows f JOIN users u ON f.following_id = u.id WHERE f.follower_id = ?`, userID)
	if rows == nil {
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

// ========== Friend Requests ==========

func handleFriendRequestAdd(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		FriendCode string `json:"friendCode"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	var target User
	err := db.QueryRow("SELECT id, name FROM users WHERE friend_code=?", req.FriendCode).Scan(&target.ID, &target.Name)
	if err != nil || target.ID == userID {
		jsonError(w, 404, "INVALID_CODE", "邀请码无效")
		return
	}
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM contacts WHERE owner_id=? AND friend_id=?", userID, target.ID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "ALREADY_FRIENDS", "已经是好友")
		return
	}
	db.QueryRow("SELECT COUNT(*) FROM friend_requests WHERE from_user_id=? AND to_user_id=? AND status='pending'",
		userID, target.ID).Scan(&cnt)
	if cnt > 0 {
		jsonError(w, 409, "REQUEST_PENDING", "已发送过请求")
		return
	}
	log.Printf("[Social] 好友请求: %s -> %s", userID, target.ID)
	dbExec("INSERT INTO friend_requests (id, from_user_id, to_user_id) VALUES (?, ?, ?)", genID(), userID, target.ID)
	peer := getPeer(userID)
	notify, _ := json.Marshal(wsEvent("friend_request", map[string]interface{}{"from": peer}))
	hub.sendToUser(target.ID, notify)
	jsonResponse(w, 200, nil)
}

func handleFriendRequestAccept(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		RequestID string `json:"requestId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	var fromID, status string
	err := db.QueryRow("SELECT from_user_id, status FROM friend_requests WHERE id=? AND to_user_id=?",
		req.RequestID, userID).Scan(&fromID, &status)
	if err != nil || status != "pending" {
		jsonError(w, 404, "REQUEST_NOT_FOUND", "请求不存在或已处理")
		return
	}
	log.Printf("[Social] 接受好友请求: %s accepted %s", userID, fromID)
	dbExec("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), userID, fromID)
	dbExec("INSERT OR IGNORE INTO contacts (id, owner_id, friend_id) VALUES (?, ?, ?)", genID(), fromID, userID)
	dbExec("UPDATE friend_requests SET status='accepted' WHERE id=?", req.RequestID)
	// 创建双方会话
	findOrCreateConversation(userID, "PRIVATE", fromID)
	findOrCreateConversation(fromID, "PRIVATE", userID)
	peer := getPeer(userID)
	notify, _ := json.Marshal(wsEvent("friend_accepted", map[string]interface{}{"byUserId": userID, "byUserName": peer.Name}))
	hub.sendToUser(fromID, notify)
	jsonResponse(w, 200, nil)
}

func handleFriendRequestReject(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		RequestID string `json:"requestId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	dbExec("UPDATE friend_requests SET status='rejected' WHERE id=? AND to_user_id=?", req.RequestID, userID)
	jsonResponse(w, 200, nil)
}

func handleFriendRequestList(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, _ := db.Query(`SELECT fr.id, fr.from_user_id, u.name, COALESCE(u.avatar,''), fr.created_at
		FROM friend_requests fr JOIN users u ON fr.from_user_id = u.id
		WHERE fr.to_user_id = ? AND fr.status = 'pending' ORDER BY fr.created_at DESC`, userID)
	if rows == nil {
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

// ========== Conversations ==========

func genConversationID(id1, id2 string) string {
	if id1 < id2 {
		return id1 + "_" + id2
	}
	return id2 + "_" + id1
}

func findOrCreateConversation(userID, convType, peerID string) string {
	var convID string
	if convType == "GROUP" {
		convID = peerID
	} else {
		convID = genConversationID(userID, peerID)
	}
	err := db.QueryRow("SELECT id FROM conversations WHERE id=? AND user_id=?", convID, userID).Scan(&convID)
	if err == nil {
		return convID
	}
	convID2 := convID
	db.Exec("INSERT INTO conversations (id, type, user_id) VALUES (?, ?, ?)",
		convID2, convType, userID)
	return convID2
}

func buildConversationPeer(userID, convType, peerID string) *Peer {
	if convType == "GROUP" && peerID != "" {
		var name, avatar string
		db.QueryRow("SELECT name, COALESCE(avatar,'') FROM groups_table WHERE id=?", peerID).Scan(&name, &avatar)
		return &Peer{ID: peerID, Name: name, Avatar: avatar}
	}
	if peerID != "" {
		return getPeer(peerID)
	}
	return nil
}

func handleGetConversations(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	rows, err := db.Query(`SELECT id, type, COALESCE(last_msg_content,''), COALESCE(last_msg_time,''),
		unread_count, muted, pinned, archived, updated_at
		FROM conversations WHERE user_id=? ORDER BY pinned DESC, updated_at DESC`, userID)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()
	var result []map[string]interface{}
	for rows.Next() {
		var id, convType, lastMsg, lastMsgTime, updatedAt string
		var unread, muted, pinned, archived int
		rows.Scan(&id, &convType, &lastMsg, &lastMsgTime, &unread, &muted, &pinned, &archived, &updatedAt)
		var peerID string
		if convType == "GROUP" {
			peerID = id
		} else {
			parts := strings.Split(id, "_")
			if len(parts) == 2 {
				if parts[0] == userID {
					peerID = parts[1]
				} else {
					peerID = parts[0]
				}
			}
		}
		peer := buildConversationPeer(userID, convType, peerID)
		var lm interface{}
		if lastMsg != "" {
			lm = map[string]string{"content": lastMsg, "createdAt": lastMsgTime}
		}
		result = append(result, map[string]interface{}{
			"id": id, "type": convType, "peer": peer,
			"lastMessage": lm, "unreadCount": unread, "updatedAt": updatedAt,
			"muted": muted == 1, "pinned": pinned == 1, "archived": archived == 1,
		})
	}
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleMarkRead(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		ConversationID string `json:"conversationId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	dbExec("UPDATE conversations SET unread_count=0 WHERE id=? AND user_id=?", req.ConversationID, userID)
	jsonResponse(w, 200, nil)
}

func handleGetConversation(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	convID := strings.TrimPrefix(r.URL.Path, "/api/conversations/")
	convID = strings.TrimSuffix(convID, "/read")

	var id, convType, lastMsg, lastMsgTime, updatedAt string
	var unread, muted, pinned, archived int
	err := db.QueryRow(`SELECT id, type, COALESCE(last_msg_content,''), COALESCE(last_msg_time,''),
		unread_count, muted, pinned, archived, updated_at
		FROM conversations WHERE id=? AND user_id=?`, convID, userID).
		Scan(&id, &convType, &lastMsg, &lastMsgTime, &unread, &muted, &pinned, &archived, &updatedAt)
	if err != nil {
		jsonError(w, 404, "CONVERSATION_NOT_FOUND", "会话不存在")
		return
	}

	var peerID string
	if convType == "GROUP" {
		peerID = id
	} else {
		parts := strings.Split(id, "_")
		if len(parts) == 2 {
			if parts[0] == userID {
				peerID = parts[1]
			} else {
				peerID = parts[0]
			}
		}
	}
	peer := buildConversationPeer(userID, convType, peerID)

	var lm interface{}
	if lastMsg != "" {
		lm = map[string]string{"content": lastMsg, "createdAt": lastMsgTime}
	}
	jsonResponse(w, 200, map[string]interface{}{
		"id": id, "type": convType, "peer": peer,
		"lastMessage": lm, "unreadCount": unread, "updatedAt": updatedAt,
		"muted": muted == 1, "pinned": pinned == 1, "archived": archived == 1,
	})
}

func handleUpdateConversation(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	convID := strings.TrimPrefix(r.URL.Path, "/api/conversations/")
	convID = strings.TrimSuffix(convID, "")

	var req struct {
		Muted    *bool  `json:"muted"`
		Pinned   *bool  `json:"pinned"`
		Archived *bool  `json:"archived"`
		Unread   *int   `json:"unread"`
		LastRead *string `json:"lastReadMessageId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	sets := []string{}
	args := []interface{}{}
	if req.Muted != nil {
		sets = append(sets, "muted=?")
		args = append(args, boolToInt(*req.Muted))
	}
	if req.Pinned != nil {
		sets = append(sets, "pinned=?")
		args = append(args, boolToInt(*req.Pinned))
	}
	if req.Archived != nil {
		sets = append(sets, "archived=?")
		args = append(args, boolToInt(*req.Archived))
	}
	if req.Unread != nil {
		sets = append(sets, "unread_count=?")
		args = append(args, *req.Unread)
	}
	if req.LastRead != nil {
		sets = append(sets, "unread_count=0")
	}
	if len(sets) == 0 {
		jsonError(w, 400, "NO_CHANGES", "没有修改")
		return
	}
	args = append(args, convID, userID)
	db.Exec("UPDATE conversations SET "+strings.Join(sets, ", ")+" WHERE id=? AND user_id=?", args...)

	// 通知其他设备
	hub.sendToUser(userID, wsEvent("conversation_updated", map[string]interface{}{
		"conversationId": convID,
	}))

	jsonResponse(w, 200, nil)
}

// ========== Messages ==========

func handleSendMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		ConversationID string      `json:"conversationId"`
		Content        string      `json:"content"`
		MessageType    string      `json:"messageType"`
		Meta           interface{} `json:"meta"`
		ReplyToID      string      `json:"replyToId"`
	}
	if err := decodeJSON(r, &req); err != nil || req.ConversationID == "" || req.Content == "" {
		jsonError(w, 400, "INVALID_PARAMS", "会话ID和内容不能为空")
		return
	}

	if req.MessageType == "" {
		req.MessageType = "TEXT"
	}

	// 查 conversation 信息
	var convType string
	err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?",
		req.ConversationID, userID).Scan(&convType)
	if err != nil {
		jsonError(w, 404, "CONVERSATION_NOT_FOUND", "会话不存在")
		return
	}

	metaJSON := "{}"
	if req.Meta != nil {
		b, _ := json.Marshal(req.Meta)
		metaJSON = string(b)
	}

	msgID := genID()
	now := time.Now().UTC().Format(time.RFC3339)
	dbExec("INSERT INTO messages (id, conversation_id, sender_id, content, message_type, meta, reply_to_id) VALUES (?, ?, ?, ?, ?, ?, ?)",
		msgID, req.ConversationID, userID, req.Content, req.MessageType, metaJSON, nullStr(req.ReplyToID))

	// 更新所有相关会话
	if convType == "GROUP" {
		// 群聊：更新其他成员未读数，更新自己的会话
		dbExec("UPDATE conversations SET last_msg_content=?, last_msg_time=?, updated_at=?, unread_count=unread_count+1 WHERE id=? AND user_id!=?",
			req.Content, now, now, req.ConversationID, userID)
		updateConversation(req.ConversationID, userID, req.Content, now, false)
	} else {
		// 私聊：更新自己的会话
		updateConversation(req.ConversationID, userID, req.Content, now, false)
		peerID := extractPeerID(req.ConversationID, userID)
		// 确保对方有会话记录并更新未读数
		ensureConversation(peerID, "PRIVATE", req.ConversationID)
		updateConversation(req.ConversationID, peerID, req.Content, now, true)
	}

	// 构造消息 payload
	sender := getPeer(userID)
	var metaObj interface{}
	if req.Meta != nil {
		metaObj = req.Meta
	} else {
		metaObj = map[string]interface{}{}
	}
	msgPayload := map[string]interface{}{
		"id": msgID, "conversationId": req.ConversationID, "senderId": userID,
		"content": req.Content, "messageType": req.MessageType, "meta": metaObj,
		"replyToId": nullStr(req.ReplyToID), "createdAt": now, "sender": sender,
	}

	// 广播给会话成员
	if convType == "GROUP" {
		rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", req.ConversationID)
		if rows != nil {
			for rows.Next() {
				var uid string
				rows.Scan(&uid)
				if uid != userID {
					hub.sendToUser(uid, wsEvent("new_message", msgPayload))
				}
			}
			rows.Close()
		}
	} else {
		parts := strings.Split(req.ConversationID, "_")
		if len(parts) == 2 {
			var peerID string
			if parts[0] == userID {
				peerID = parts[1]
			} else {
				peerID = parts[0]
			}
			hub.sendToUser(peerID, wsEvent("new_message", msgPayload))
			if _, ok := hub.clients[peerID]; !ok {
				dbExec("INSERT INTO offline_messages (id, receiver_id, payload) VALUES (?, ?, ?)",
					genID(), peerID, mustJSON(wsEvent("new_message", msgPayload)))
			}
		}
	}

	log.Printf("[Message] 发送消息: user=%s conv=%s msgId=%s", userID, req.ConversationID, msgID)
	jsonResponse(w, 200, map[string]interface{}{"msgId": msgID})
}

func handleGetMessages(w http.ResponseWriter, r *http.Request) {
	convID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	convID = strings.Split(convID, "?")[0]
	limit := 30
	if l := r.URL.Query().Get("limit"); l != "" {
		fmt.Sscanf(l, "%d", &limit)
	}
	lastID := r.URL.Query().Get("lastId")

	query := `SELECT m.id, m.conversation_id, m.sender_id, m.content, COALESCE(m.message_type,'TEXT'),
		COALESCE(m.meta,'{}'), COALESCE(m.reply_to_id,''), COALESCE(m.edited_at,''),
		COALESCE(m.deleted_at,''), m.created_at,
		u.id, u.name, COALESCE(u.avatar,'')
		FROM messages m JOIN users u ON m.sender_id = u.id
		WHERE m.conversation_id = ? AND m.deleted_at IS NULL`
	args := []interface{}{convID}

	if lastID != "" {
		var cursorTime string
		db.QueryRow("SELECT created_at FROM messages WHERE id=?", lastID).Scan(&cursorTime)
		if cursorTime != "" {
			query += " AND m.created_at < ?"
			args = append(args, cursorTime)
		}
	}
	query += " ORDER BY m.created_at DESC LIMIT ?"
	args = append(args, limit)

	rows, err := db.Query(query, args...)
	if err != nil {
		jsonResponse(w, 200, []interface{}{})
		return
	}
	defer rows.Close()

	var msgs []map[string]interface{}
	for rows.Next() {
		var id, cID, senderID, content, messageType, metaStr, replyTo, editedAt, deletedAt, createdAt string
		var sID, sName, sAvatar string
		rows.Scan(&id, &cID, &senderID, &content, &messageType, &metaStr, &replyTo, &editedAt, &deletedAt, &createdAt, &sID, &sName, &sAvatar)
		var meta interface{}
		json.Unmarshal([]byte(metaStr), &meta)
		if meta == nil {
			meta = map[string]interface{}{}
		}
		msgs = append(msgs, map[string]interface{}{
			"id": id, "conversationId": cID, "senderId": senderID,
			"content": content, "messageType": messageType, "meta": meta,
			"replyToId": nullStr(replyTo), "editedAt": nullStr(editedAt),
			"deletedAt": nullStr(deletedAt), "createdAt": createdAt,
			"sender": map[string]string{"id": sID, "name": sName, "avatar": sAvatar},
		})
	}
	for i, j := 0, len(msgs)-1; i < j; i, j = i+1, j-1 {
		msgs[i], msgs[j] = msgs[j], msgs[i]
	}
	if msgs == nil {
		msgs = []map[string]interface{}{}
	}
	jsonResponse(w, 200, msgs)
}

// broadcastToConversation 向对话所有成员广播事件
func broadcastToConversation(convID, event string, payload map[string]interface{}) {
	var convType string
	err := db.QueryRow("SELECT type FROM conversations WHERE id=? LIMIT 1", convID).Scan(&convType)
	if err != nil {
		return
	}
	if convType == "GROUP" {
		rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID)
		if rows != nil {
			for rows.Next() {
				var uid string
				rows.Scan(&uid)
				hub.sendToUser(uid, wsEvent(event, payload))
			}
			rows.Close()
		}
	} else {
		// PRIVATE: broadcast to all users who have this conversation
		rows, _ := db.Query("SELECT user_id FROM conversations WHERE id=?", convID)
		if rows != nil {
			for rows.Next() {
				var uid string
				rows.Scan(&uid)
				hub.sendToUser(uid, wsEvent(event, payload))
			}
			rows.Close()
		}
	}
}

func handleEditMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	path := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	path = strings.TrimSuffix(path, "/edit")
	msgID := path
	var req struct {
		Content string `json:"content"`
	}
	if err := decodeJSON(r, &req); err != nil || req.Content == "" {
		jsonError(w, 400, "INVALID_PARAMS", "内容不能为空")
		return
	}
	var senderID, convID string
	err := db.QueryRow("SELECT sender_id, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "只能编辑自己的消息")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	log.Printf("[Message] 编辑消息: user=%s msg=%s", userID, msgID)
	dbExec("UPDATE messages SET content=?, edited_at=? WHERE id=?", req.Content, now, msgID)
	broadcastToConversation(convID, "message_edited", map[string]interface{}{
		"msgId":    msgID,
		"content":  req.Content,
		"editedAt": now,
	})
	jsonResponse(w, 200, nil)
}

func handleDeleteMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	msgID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	msgID = strings.TrimSuffix(msgID, "")
	var senderID, convID string
	err := db.QueryRow("SELECT sender_id, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "只能删除自己的消息")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	log.Printf("[Message] 删除消息: user=%s msg=%s", userID, msgID)
	dbExec("UPDATE messages SET deleted_at=? WHERE id=?", now, msgID)
	broadcastToConversation(convID, "message_deleted", map[string]interface{}{
		"msgId":     msgID,
		"deletedAt": now,
	})
	jsonResponse(w, 200, nil)
}

func handleRevokeMessage(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	msgID := strings.TrimPrefix(r.URL.Path, "/api/messages/")
	msgID = strings.TrimSuffix(msgID, "/revoke")
	var senderID, createdAt, convID string
	err := db.QueryRow("SELECT sender_id, created_at, conversation_id FROM messages WHERE id=?", msgID).Scan(&senderID, &createdAt, &convID)
	if err != nil || senderID != userID {
		jsonError(w, 403, "NOT_MESSAGE_OWNER", "只能撤回自己的消息")
		return
	}
	t, _ := time.Parse(time.RFC3339, createdAt)
	if time.Since(t) > 30*time.Minute {
		jsonError(w, 400, "REVOKE_TIMEOUT", "超过30分钟无法撤回")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	sender := getPeer(userID)
	log.Printf("[Message] 撤回消息: user=%s msg=%s", userID, msgID)
	dbExec("DELETE FROM messages WHERE id=?", msgID)
	broadcastToConversation(convID, "message_revoked", map[string]interface{}{
		"msgId":      msgID,
		"senderId":   userID,
		"senderName": sender.Name,
		"revokedAt":  now,
	})
	jsonResponse(w, 200, nil)
}

// ========== Groups ==========

func handleCreateGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		Name      string   `json:"name"`
		Avatar    string   `json:"avatar"`
		MemberIDs []string `json:"memberIds"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	log.Printf("[Group] 创建群组: %s by %s", req.Name, userID)
	if req.Name == "" {
		req.Name = "新建群组"
	}
	groupID := genID()
	groupCode := genGroupCode()
	tx, _ := db.Begin()
	tx.Exec("INSERT INTO groups_table (id, name, group_code, avatar) VALUES (?, ?, ?, ?)",
		groupID, req.Name, groupCode, req.Avatar)
	tx.Exec("INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, 'OWNER')", groupID, userID)
	now := time.Now().UTC().Format(time.RFC3339)
	convID := findOrCreateConversation(userID, "GROUP", groupID)
	tx.Exec("UPDATE conversations SET last_msg_content='群组创建成功', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, convID, userID)
	for _, mid := range req.MemberIDs {
		if mid == userID {
			continue
		}
		tx.Exec("INSERT OR IGNORE INTO group_members (group_id, user_id, role) VALUES (?, ?, 'MEMBER')", groupID, mid)
		mConvID := findOrCreateConversation(mid, "GROUP", groupID)
		tx.Exec("UPDATE conversations SET last_msg_content='你已加入群聊', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, mConvID, mid)
	}
	tx.Commit()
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
		jsonError(w, 400, "INVALID_PARAMS", "请输入邀请码")
		return
	}
	var groupID, groupName string
	err := db.QueryRow("SELECT id, name FROM groups_table WHERE group_code=?", strings.ToUpper(req.GroupCode)).Scan(&groupID, &groupName)
	if err != nil {
		jsonError(w, 404, "GROUP_NOT_FOUND", "未找到该群组")
		return
	}
	log.Printf("[Group] 加入群组: user=%s group=%s", userID, groupID)
	_, err = db.Exec("INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, 'MEMBER')", groupID, userID)
	if err != nil {
		jsonError(w, 409, "ALREADY_MEMBER", "已在群内")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	convID := findOrCreateConversation(userID, "GROUP", groupID)
	db.Exec("UPDATE conversations SET last_msg_content='你已加入群聊', last_msg_time=?, updated_at=? WHERE id=? AND user_id=?", now, now, convID, userID)
	jsonResponse(w, 200, map[string]interface{}{"groupName": groupName, "groupId": groupID})
}

func handleLeaveGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupID string `json:"groupId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	dbExec("DELETE FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, userID)
	dbExec("DELETE FROM conversations WHERE id=? AND user_id=?", req.GroupID, userID)
	jsonResponse(w, 200, nil)
}

func handleDestroyGroup(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupID string `json:"groupId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	log.Printf("[Group] 解散群组: %s by %s", req.GroupID, userID)
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, userID).Scan(&role)
	if err != nil || role != "OWNER" {
		jsonError(w, 403, "NOT_OWNER", "只有群主才能解散群组")
		return
	}
	tx, _ := db.Begin()
	tx.Exec("DELETE FROM conversations WHERE id=?", req.GroupID)
	tx.Exec("DELETE FROM messages WHERE conversation_id=?", req.GroupID)
	tx.Exec("DELETE FROM group_members WHERE group_id=?", req.GroupID)
	tx.Exec("DELETE FROM groups_table WHERE id=?", req.GroupID)
	tx.Commit()
	hub.broadcastAll(wsEvent("group_destroyed", map[string]interface{}{"groupId": req.GroupID}))
	jsonResponse(w, 200, nil)
}

func handleKickMember(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	var req struct {
		GroupID      string `json:"groupId"`
		TargetUserID string `json:"targetUserId"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, userID).Scan(&role)
	if err != nil || (role != "OWNER" && role != "ADMIN") {
		jsonError(w, 403, "NOT_ADMIN", "权限不足")
		return
	}
	log.Printf("[Group] 踢人: target=%s from group=%s by %s", req.TargetUserID, req.GroupID, userID)
	dbExec("DELETE FROM group_members WHERE group_id=? AND user_id=?", req.GroupID, req.TargetUserID)
	dbExec("DELETE FROM conversations WHERE id=? AND user_id=?", req.GroupID, req.TargetUserID)
	jsonResponse(w, 200, nil)
}

func handleGetGroupInfo(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	groupID := strings.TrimPrefix(r.URL.Path, "/api/groups/")
	groupID = strings.Split(groupID, "?")[0]
	var role string
	err := db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role)
	if err != nil {
		jsonError(w, 403, "NOT_GROUP_MEMBER", "不是群成员")
		return
	}
	var group Group
	err = db.QueryRow("SELECT id, name, group_code, COALESCE(announcement,''), created_at FROM groups_table WHERE id=?", groupID).
		Scan(&group.ID, &group.Name, &group.GroupCode, &group.Announcement, &group.CreatedAt)
	if err != nil {
		jsonError(w, 404, "GROUP_NOT_FOUND", "群组不存在")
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
	db.QueryRow("SELECT COUNT(*) FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&cnt)
	if cnt == 0 {
		jsonError(w, 403, "NOT_GROUP_MEMBER", "不是群成员")
		return
	}
	rows, _ := db.Query(`SELECT u.id, u.name, COALESCE(u.avatar,''), COALESCE(u.bio,''), gm.role
		FROM group_members gm JOIN users u ON gm.user_id = u.id WHERE gm.group_id = ?`, groupID)
	if rows == nil {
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleUpdateAnnouncement(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/groups/"), "/")
	groupID := parts[0]
	var role string
	db.QueryRow("SELECT role FROM group_members WHERE group_id=? AND user_id=?", groupID, userID).Scan(&role)
	if role != "OWNER" && role != "ADMIN" {
		jsonError(w, 403, "NOT_ADMIN", "权限不足")
		return
	}
	var req struct {
		Announcement string `json:"announcement"`
	}
	if err := decodeJSON(r, &req); err != nil {
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	db.Exec("UPDATE groups_table SET announcement=? WHERE id=?", req.Announcement, groupID)
	jsonResponse(w, 200, map[string]interface{}{"groupId": groupID, "announcement": req.Announcement})
}

type Group struct {
	ID           string `json:"id"`
	Name         string `json:"name"`
	GroupCode    string `json:"groupCode"`
	Announcement string `json:"announcement"`
	Avatar       string `json:"avatar,omitempty"`
	CreatedAt    string `json:"createdAt"`
}

// ========== Upload ==========

func handleUpload(w http.ResponseWriter, r *http.Request) {
	r.ParseMultipartForm(32 << 20)
	file, handler, err := r.FormFile("file")
	if err != nil {
		jsonError(w, 400, "NO_FILE", "请选择文件")
		return
	}
	defer file.Close()

	os.MkdirAll("uploads", 0755)
	ext := filepath.Ext(handler.Filename)
	filename := genID() + ext
	savePath := filepath.Join("uploads", filename)
	dst, _ := os.Create(savePath)
	defer dst.Close()
	io.Copy(dst, file)

	hash := sha256.New()
	dst.Seek(0, 0)
	io.Copy(hash, dst)
	sha256hash := hex.EncodeToString(hash.Sum(nil))

	url := "/uploads/" + filename
	log.Printf("[Upload] 文件上传: name=%s size=%d mime=%s", handler.Filename, handler.Size, handler.Header.Get("Content-Type"))
	jsonResponse(w, 200, UploadResult{
		URL: url, Name: handler.Filename,
		MIME: handler.Header.Get("Content-Type"),
		Size: handler.Size, SHA256: sha256hash,
	})
}

// ========== Timeline ==========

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
		jsonError(w, 400, "INVALID_PARAMS", "请求格式错误")
		return
	}
	if req.Content == "" && len(req.Images) == 0 && req.Video == "" {
		jsonError(w, 400, "EMPTY_CONTENT", "内容不能为空")
		return
	}
	channel := req.Channel
	if channel == "" {
		channel = "PUBLIC"
	}
	imagesJSON := "[]"
	if len(req.Images) > 0 {
		b, _ := json.Marshal(req.Images)
		imagesJSON = string(b)
	}
	postID := genID()
	log.Printf("[Timeline] 发布帖子: user=%s post=%s channel=%s", userID, postID, channel)
	dbExec("INSERT INTO posts (id, user_id, content, images, video, channel, reply_to_post_id) VALUES (?, ?, ?, ?, ?, ?, ?)",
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
	case "":
		whereClause = " WHERE p.channel = 'PUBLIC' OR p.user_id = ? OR p.user_id IN (SELECT friend_id FROM contacts WHERE owner_id = ?) OR p.user_id IN (SELECT following_id FROM follows WHERE follower_id = ?)"
		args = append(args, userID, userID, userID)
	default:
		if strings.HasPrefix(channel, "USER:") {
			uid := strings.TrimPrefix(channel, "USER:")
			whereClause = " WHERE p.user_id = ?"
			args = append(args, uid)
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
		db.QueryRow("SELECT created_at FROM posts WHERE id=?", lastID).Scan(&cursorTime)
		if cursorTime != "" {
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
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}

func handleDeletePost(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	postID := strings.TrimPrefix(r.URL.Path, "/api/posts/")
	var ownerID string
	db.QueryRow("SELECT user_id FROM posts WHERE id=?", postID).Scan(&ownerID)
	if ownerID != userID {
		jsonError(w, 403, "NOT_POST_OWNER", "只能删除自己的帖子")
		return
	}
	dbExec("DELETE FROM post_comments WHERE post_id=?", postID)
	dbExec("DELETE FROM post_likes WHERE post_id=?", postID)
	dbExec("DELETE FROM posts WHERE id=?", postID)
	jsonResponse(w, 200, nil)
}

func handleLikePost(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	postID := strings.TrimPrefix(r.URL.Path, "/api/posts/")
	postID = strings.TrimSuffix(postID, "/like")
	var cnt int
	db.QueryRow("SELECT COUNT(*) FROM post_likes WHERE user_id=? AND post_id=?", userID, postID).Scan(&cnt)
	if cnt > 0 {
		log.Printf("[Timeline] 取消点赞: user=%s post=%s", userID, postID)
		dbExec("DELETE FROM post_likes WHERE user_id=? AND post_id=?", userID, postID)
		dbExec("UPDATE posts SET likes_count = likes_count - 1 WHERE id=? AND likes_count > 0", postID)
		jsonResponse(w, 200, map[string]bool{"liked": false})
	} else {
		log.Printf("[Timeline] 点赞: user=%s post=%s", userID, postID)
		dbExec("INSERT INTO post_likes (user_id, post_id) VALUES (?, ?)", userID, postID)
		dbExec("UPDATE posts SET likes_count = likes_count + 1 WHERE id=?", postID)

		// 广播点赞事件
		peer := getPeer(userID)
		hub.broadcastAll(wsEvent("new_like", map[string]interface{}{
			"postId": postID, "userId": userID, "userName": peer.Name,
		}))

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
			jsonError(w, 400, "EMPTY_CONTENT", "评论内容不能为空")
			return
		}
		commentID := genID()
		dbExec("INSERT INTO post_comments (id, post_id, user_id, content, reply_to_comment_id) VALUES (?, ?, ?, ?, ?)",
			commentID, postID, userID, req.Content, nullStr(req.ReplyToCommentID))
		dbExec("UPDATE posts SET comments_count = comments_count + 1 WHERE id=?", postID)
		peer := getPeer(userID)

		// 广播新评论事件给帖子作者
		var postOwnerID string
		db.QueryRow("SELECT user_id FROM posts WHERE id=?", postID).Scan(&postOwnerID)
		commentPayload := map[string]interface{}{
			"postId":  postID,
			"comment": map[string]interface{}{
				"id": commentID, "userId": userID, "userName": peer.Name, "avatar": peer.Avatar,
				"content": req.Content, "replyToCommentId": req.ReplyToCommentID,
				"createdAt": time.Now().UTC().Format(time.RFC3339),
			},
		}
		hub.broadcastAll(wsEvent("new_comment", commentPayload))

		jsonResponse(w, 200, Comment{
			ID: commentID, UserID: userID, UserName: peer.Name, Avatar: peer.Avatar,
			Content: req.Content, ReplyToCommentID: req.ReplyToCommentID,
			CreatedAt: time.Now().UTC().Format(time.RFC3339),
		})
	} else {
		rows, _ := db.Query(`SELECT pc.id, pc.user_id, u.name, COALESCE(u.avatar,''), pc.content,
			COALESCE(pc.reply_to_comment_id,''), pc.created_at
			FROM post_comments pc JOIN users u ON pc.user_id = u.id
			WHERE pc.post_id = ? ORDER BY pc.created_at ASC`, postID)
		if rows == nil {
			jsonResponse(w, 200, []interface{}{})
			return
		}
		defer rows.Close()
		var comments []map[string]interface{}
		for rows.Next() {
			var id, uid, name, avatar, content, replyTo, createdAt string
			rows.Scan(&id, &uid, &name, &avatar, &content, &replyTo, &createdAt)
			comments = append(comments, map[string]interface{}{
				"id": id, "userId": uid, "userName": name, "avatar": avatar,
				"content": content, "replyToCommentId": nullStr(replyTo), "createdAt": createdAt,
			})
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
		jsonError(w, 400, "INVALID_PARAMS", "路径格式错误")
		return
	}
	targetUserID := parts[0]
	rows, _ := db.Query(`SELECT p.id, p.user_id, u.name, COALESCE(u.avatar,''), p.content, p.images,
		COALESCE(p.video,''), p.channel, p.likes_count, p.comments_count, p.created_at
		FROM posts p JOIN users u ON p.user_id = u.id WHERE p.user_id = ? ORDER BY p.created_at DESC LIMIT 20`, targetUserID)
	if rows == nil {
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
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}

// ========== Search ==========

func handleSearch(w http.ResponseWriter, r *http.Request) {
	userID := getUserID(r)
	searchType := r.URL.Query().Get("type")
	query := r.URL.Query().Get("q")
	limitStr := r.URL.Query().Get("limit")
	convID := r.URL.Query().Get("conversationId")

	if query == "" {
		jsonError(w, 400, "INVALID_PARAMS", "搜索关键词不能为空")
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

func handleSearchUsersImpl(w http.ResponseWriter, q string, limit int) {
	rows, err := db.Query(`SELECT id, name, COALESCE(avatar,''), COALESCE(bio,''), friend_code
		FROM users WHERE name LIKE ? OR friend_code LIKE ? LIMIT ?`,
		"%"+q+"%", "%"+q+"%", limit)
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleSearchGroupsImpl(w http.ResponseWriter, q string, limit int) {
	rows, err := db.Query(`SELECT id, name, group_code, COALESCE(avatar,''), created_at
		FROM groups_table WHERE name LIKE ? LIMIT ?`, "%"+q+"%", limit)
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

func handleSearchPostsImpl(w http.ResponseWriter, userID, q string, limit int) {
	rows, err := db.Query(`SELECT p.id, p.user_id, u.name, COALESCE(u.avatar,''), p.content, p.images,
		COALESCE(p.video,''), p.channel, p.likes_count, p.comments_count, p.created_at,
		CASE WHEN pl.user_id IS NOT NULL THEN 1 ELSE 0 END as liked
		FROM posts p JOIN users u ON p.user_id = u.id
		LEFT JOIN post_likes pl ON p.id = pl.post_id AND pl.user_id = ?
		WHERE p.content LIKE ? AND p.channel IN ('PUBLIC', 'FRIENDS')
		ORDER BY p.created_at DESC LIMIT ?`,
		userID, "%"+q+"%", limit)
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
	if posts == nil {
		posts = []map[string]interface{}{}
	}
	jsonResponse(w, 200, posts)
}

func handleSearchMessagesImpl(w http.ResponseWriter, userID, q string, limit int, convID string) {
	query := `SELECT m.id, m.conversation_id, m.sender_id, m.content, m.created_at,
		u.id, u.name, COALESCE(u.avatar,'')
		FROM messages m JOIN users u ON m.sender_id = u.id
		WHERE m.content LIKE ? AND m.deleted_at IS NULL`
	args := []interface{}{"%" + q + "%"}

	if convID != "" {
		query += " AND m.conversation_id = ?"
		args = append(args, convID)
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
	if result == nil {
		result = []map[string]interface{}{}
	}
	jsonResponse(w, 200, result)
}

// ========== System ==========

func handleSystemConfig(w http.ResponseWriter, r *http.Request) {
	jsonResponse(w, 200, map[string]interface{}{
		"maxUploadSize":       33554432,
		"maxImageCount":       9,
		"supportedMessageTypes": []string{"TEXT", "IMAGE", "VIDEO", "FILE", "VOICE", "SYSTEM"},
		"supportedChannels":   []string{"PUBLIC", "FRIENDS"},
		"serverVersion":       "2.0.0",
	})
}

// ========== WebSocket ==========

var upgrader = websocket.Upgrader{CheckOrigin: func(r *http.Request) bool { return true }}

func handleWebSocket(w http.ResponseWriter, r *http.Request) {
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	client := &WSClient{conn: conn, send: make(chan []byte, 256)}
	go func() {
		defer func() {
			hub.unregister <- client
			conn.Close()
		}()
		for {
			_, msg, err := conn.ReadMessage()
			if err != nil {
				break
			}
			var data map[string]interface{}
			if err := json.Unmarshal(msg, &data); err != nil {
				continue
			}
			event, _ := data["event"].(string)
		 eventdata, _ := data["data"].(map[string]interface{})
			if eventdata == nil {
				eventdata = map[string]interface{}{}
			}
			switch event {
			case "auth":
				tokenStr, _ := eventdata["token"].(string)
				token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
					return jwtSecret, nil
				})
				if err != nil || !token.Valid {
					conn.Close()
					return
				}
				claims := token.Claims.(jwt.MapClaims)
				userID, _ := claims["userId"].(string)
				client.userID = userID
				hub.register <- client

				now := time.Now().UTC().Format(time.RFC3339)
				dbExec("UPDATE users SET last_seen=? WHERE id=?", now, userID)

				rows, _ := db.Query("SELECT id, payload FROM offline_messages WHERE receiver_id=? ORDER BY created_at ASC", userID)
				if rows != nil {
					for rows.Next() {
						var id, payload string
						rows.Scan(&id, &payload)
						client.send <- []byte(payload)
					}
					rows.Close()
					dbExec("DELETE FROM offline_messages WHERE receiver_id=?", userID)
				}
				log.Printf("🔌 用户 %s 上线", userID)

			case "typing":
				targetID, _ := eventdata["targetId"].(string)
				peer := getPeer(client.userID)
				hub.sendToUser(targetID, wsEvent("typing", map[string]interface{}{
					"senderId": client.userID, "senderName": peer.Name,
				}))

			case "read":
				convID, _ := eventdata["conversationId"].(string)
				if convID != "" {
					dbExec("UPDATE conversations SET unread_count=0 WHERE id=? AND user_id=?", convID, client.userID)
					// 发送已读回执给对方
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?", convID, client.userID).Scan(&convType)
					if err == nil {
						receiptPayload := map[string]interface{}{
							"conversationId": convID,
							"readerId":       client.userID,
							"readAt":         time.Now().UTC().Format(time.RFC3339),
						}
						if convType == "GROUP" {
							rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID)
							if rows != nil {
								for rows.Next() {
									var uid string
									rows.Scan(&uid)
									if uid != client.userID {
										hub.sendToUser(uid, wsEvent("read_receipt", receiptPayload))
									}
								}
								rows.Close()
							}
						} else {
							peerID := extractPeerID(convID, client.userID)
							hub.sendToUser(peerID, wsEvent("read_receipt", receiptPayload))
						}
					}
				}

			case "message":
				clientMsgID, _ := eventdata["clientMsgId"].(string)
				convID, _ := eventdata["conversationId"].(string)
				content, _ := eventdata["content"].(string)
				if clientMsgID != "" && convID != "" && content != "" {
					var convType string
					err := db.QueryRow("SELECT type FROM conversations WHERE id=? AND user_id=?",
						convID, client.userID).Scan(&convType)
					if err == nil {
						msgID := genID()
						now := time.Now().UTC().Format(time.RFC3339)
						dbExec("INSERT INTO messages (id, conversation_id, sender_id, content) VALUES (?, ?, ?, ?)",
							msgID, convID, client.userID, content)

						// 更新发送者会话
						updateConversation(convID, client.userID, content, now, false)

						// 构造消息 payload
						sender := getPeer(client.userID)
						msgPayload := map[string]interface{}{
							"id": msgID, "conversationId": convID, "senderId": client.userID,
							"content": content, "messageType": "TEXT", "meta": map[string]interface{}{},
							"createdAt": now, "sender": sender,
						}

						// 广播给其他成员
						if convType == "GROUP" {
							rows, _ := db.Query("SELECT user_id FROM group_members WHERE group_id=?", convID)
							if rows != nil {
								for rows.Next() {
									var uid string
									rows.Scan(&uid)
									if uid != client.userID {
										ensureConversation(uid, "GROUP", convID)
										updateConversation(convID, uid, content, now, true)
										hub.sendToUser(uid, wsEvent("new_message", msgPayload))
									}
								}
								rows.Close()
							}
						} else {
							peerID := extractPeerID(convID, client.userID)
							ensureConversation(peerID, "PRIVATE", convID)
							updateConversation(convID, peerID, content, now, true)
							hub.sendToUser(peerID, wsEvent("new_message", msgPayload))
							if _, ok := hub.clients[peerID]; !ok {
								dbExec("INSERT INTO offline_messages (id, receiver_id, payload) VALUES (?, ?, ?)",
									genID(), peerID, mustJSON(wsEvent("new_message", msgPayload)))
							}
						}

						client.send <- wsEvent("message_ack", map[string]interface{}{
							"clientMsgId": clientMsgID,
							"msgId":       msgID,
							"createdAt":   now,
						})
					}
				}
			}
		}
	}()

	go func() {
		defer func() {
			if r := recover(); r != nil {
				log.Printf("WebSocket writer recovered: %v", r)
			}
		}()
		for msg := range client.send {
			if err := conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				break
			}
		}
	}()
}

// ========== Main ==========
// 程序入口：初始化数据库、启动 WebSocket Hub、注册路由、启动 HTTP 服务器
// 支持优雅关闭（SIGINT/SIGTERM）
func main() {
	jwtSecret = []byte(os.Getenv("JWT_SECRET"))
	if len(jwtSecret) == 0 {
		jwtSecret = []byte(defaultJWTSecret)
	}

	initDB()
	defer db.Close()
	go hub.run()

	mux := http.NewServeMux()

	// System
	mux.HandleFunc("/api/system/config", cors(logRequest(handleSystemConfig)))

	// Auth
	mux.HandleFunc("/api/auth/register", cors(logRequest(handleRegister)))
	mux.HandleFunc("/api/auth/login", cors(logRequest(handleLogin)))
	mux.HandleFunc("/api/auth/me", cors(logRequest(authenticate(handleGetMe))))
	mux.HandleFunc("/api/auth/profile", cors(logRequest(authenticate(handleUpdateProfile))))

	// Users
	mux.HandleFunc("/api/users/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/users/")
		parts := strings.Split(path, "/")
		if len(parts) >= 2 && parts[1] == "posts" {
			handleGetUserPosts(w, r)
		} else {
			handleGetUser(w, r)
		}
	}))))

	// Friends & Social
	mux.HandleFunc("/api/friends/add", cors(logRequest(authenticate(handleAddFriend))))
	mux.HandleFunc("/api/friends/list", cors(logRequest(authenticate(handleFriendList))))
	mux.HandleFunc("/api/follow", cors(logRequest(authenticate(handleFollow))))
	mux.HandleFunc("/api/follow/", cors(logRequest(authenticate(handleUnfollow))))
	mux.HandleFunc("/api/following", cors(logRequest(authenticate(handleGetFollowing))))

	// Friend Requests
	mux.HandleFunc("/api/friends/request", cors(logRequest(authenticate(handleFriendRequestAdd))))
	mux.HandleFunc("/api/friends/accept", cors(logRequest(authenticate(handleFriendRequestAccept))))
	mux.HandleFunc("/api/friends/reject", cors(logRequest(authenticate(handleFriendRequestReject))))
	mux.HandleFunc("/api/friends/requests", cors(logRequest(authenticate(handleFriendRequestList))))

	// Conversations
	mux.HandleFunc("/api/conversations", cors(logRequest(authenticate(handleGetConversations))))
	mux.HandleFunc("/api/conversations/", cors(logRequest(authenticate(func(w http.ResponseWriter, r *http.Request) {
		path := strings.TrimPrefix(r.URL.Path, "/api/conversations/")
		if path == "read" {
			handleMarkRead(w, r)
		} else if r.Method == "PATCH" {
			handleUpdateConversation(w, r)
		} else {
			handleGetConversation(w, r)
		}
	}))))

	// Messages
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

	// Groups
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
		} else {
			handleGetGroupInfo(w, r)
		}
	}))))

	// Upload
	mux.HandleFunc("/api/upload", cors(logRequest(authenticate(handleUpload))))
	mux.Handle("/uploads/", http.StripPrefix("/uploads/", http.FileServer(http.Dir("uploads"))))

	// Timeline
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

	// Search
	mux.HandleFunc("/api/search", cors(logRequest(authenticate(handleSearch))))

	// WebSocket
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
		Addr:    "0.0.0.0:" + port,
		Handler: mux,
	}

	go func() {
		log.Printf("✨ MOMO Talk Engine v2.0 Online | :%s", port)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("Server error: %v", err)
		}
	}()

	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit
	log.Println("正在关闭服务器...")

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		log.Printf("服务器关闭错误: %v", err)
	}
	log.Println("服务器已关闭")
}

func cors(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		if r.Method == "OPTIONS" {
			w.WriteHeader(204)
			return
		}
		next(w, r)
	}
}

func mustJSON(v interface{}) string {
	b, _ := json.Marshal(v)
	return string(b)
}
