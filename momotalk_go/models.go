package main

type User struct {
	ID           string `json:"id"`
	Name         string `json:"name"`
	Password     string `json:"-"`
	FriendCode   string `json:"friendCode"`
	Avatar       string `json:"avatar,omitempty"`
	Bio          string `json:"bio,omitempty"`
	Role         string `json:"role,omitempty"`
	Banned       bool   `json:"banned"`
	BannedUntil  string `json:"bannedUntil,omitempty"`
	LastSeen     string `json:"lastSeen,omitempty"`
	CreatedAt    string `json:"createdAt,omitempty"`
	TokenVersion int    `json:"-"`
}

type Peer struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar"`
}

type Conversation struct {
	ID          string       `json:"id"`
	Type        string       `json:"type"`
	Peer        *Peer        `json:"peer,omitempty"`
	LastMessage *LastMessage `json:"lastMessage,omitempty"`
	UnreadCount int          `json:"unreadCount"`
	UpdatedAt   string       `json:"updatedAt"`
}

type LastMessage struct {
	Content   string `json:"content"`
	SenderID  string `json:"senderId"`
	CreatedAt string `json:"createdAt"`
}

type Message struct {
	ID             string      `json:"id"`
	ConversationID string      `json:"conversationId"`
	SenderID       string      `json:"senderId"`
	Content        string      `json:"content"`
	MessageType    string      `json:"messageType"`
	Meta           interface{} `json:"meta"`
	ReplyToID      string      `json:"replyToId,omitempty"`
	EditedAt       string      `json:"editedAt,omitempty"`
	DeletedAt      string      `json:"deletedAt,omitempty"`
	CreatedAt      string      `json:"createdAt"`
	Sender         *Peer       `json:"sender,omitempty"`
}

type Post struct {
	ID            string   `json:"id"`
	UserID        string   `json:"userId"`
	UserName      string   `json:"userName"`
	Avatar        string   `json:"avatar"`
	Content       string   `json:"content"`
	Images        []string `json:"images"`
	Video         string   `json:"video"`
	Channel       string   `json:"channel"`
	ReplyToPostID string   `json:"replyToPostId,omitempty"`
	LikesCount    int      `json:"likesCount"`
	CommentsCount int      `json:"commentsCount"`
	Liked         bool     `json:"liked"`
	EditedAt      string   `json:"editedAt,omitempty"`
	CreatedAt     string   `json:"createdAt"`
}

type Comment struct {
	ID               string `json:"id"`
	UserID           string `json:"userId"`
	UserName         string `json:"userName"`
	Avatar           string `json:"avatar"`
	Content          string `json:"content"`
	ReplyToCommentID string `json:"replyToCommentId,omitempty"`
	CreatedAt        string `json:"createdAt"`
}

type UploadResult struct {
	URL    string `json:"url"`
	Name   string `json:"name"`
	MIME   string `json:"mime"`
	Size   int64  `json:"size"`
	SHA256 string `json:"sha256"`
}

type APIResponse struct {
	Success bool        `json:"success"`
	Data    interface{} `json:"data,omitempty"`
	Error   *ErrorBody  `json:"error,omitempty"`
}

type ErrorBody struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

type Group struct {
	ID           string `json:"id"`
	Name         string `json:"name"`
	GroupCode    string `json:"groupCode"`
	Announcement string `json:"announcement"`
	Avatar       string `json:"avatar,omitempty"`
	CreatedAt    string `json:"createdAt"`
}
