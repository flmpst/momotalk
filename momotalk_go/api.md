# MoMoTalk API 文档

## 统一响应格式

**成功响应：**
```json
{
  "success": true,
  "data": { ... }
}
```
如果操作成功但无需返回数据，`data` 为 `null`。

**错误响应：**
```json
{
  "success": false,
  "error": {
    "code": "ERROR_CODE",
    "message": "错误描述"
  }
}
```

## 错误码速查

| HTTP | 错误码 | 说明 |
|------|--------|------|
| 400 | INVALID_PARAMS | 参数格式错误 |
| 400 | NO_CHANGES | 没有修改 |
| 400 | REVOKE_TIMEOUT | 撤回超时（30分钟） |
| 400 | EMPTY_CONTENT | 内容为空 |
| 400 | NO_FILE | 未选择文件 |
| 401 | UNAUTHORIZED | 未提供认证令牌 |
| 401 | INVALID_TOKEN | 令牌无效或已过期 |
| 401 | AUTH_FAILED | 用户名或密码错误 |
| 403 | NOT_MESSAGE_OWNER | 只能操作自己的消息 |
| 403 | NOT_POST_OWNER | 只能操作自己的帖子 |
| 403 | NOT_OWNER | 只有群主才能执行 |
| 403 | NOT_ADMIN | 权限不足（需管理员） |
| 403 | NOT_GROUP_MEMBER | 不是群成员 |
| 404 | USER_NOT_FOUND | 用户不存在 |
| 404 | GROUP_NOT_FOUND | 群组不存在 |
| 404 | CONVERSATION_NOT_FOUND | 会话不存在 |
| 404 | REQUEST_NOT_FOUND | 请求不存在或已处理 |
| 404 | INVALID_CODE | 邀请码无效 |
| 409 | USER_EXISTS | 用户名已存在 |
| 409 | ALREADY_FRIENDS | 已是好友 |
| 409 | ALREADY_FOLLOWING | 已关注 |
| 409 | REQUEST_PENDING | 请求已发送 |
| 409 | ALREADY_MEMBER | 已在群内 |
| 500 | INTERNAL_ERROR | 服务器内部错误 |

## 认证方式

所有需要认证的接口在请求头携带 JWT Token：
```
Authorization: Bearer {token}
```
Token 有效期 30 天。Token 支持版本控制（`token_version` 字段），修改密码或管理员手动操作可使旧令牌失效。

---

## 会话管理模块

### GET /api/sessions
获取当前用户的所有活跃会话（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "sessionId": "string",
      "device": "pc" | "phone" | "pad" | "unknown",
      "remoteAddr": "string",
      "connected": true,
      "createdAt": "datetime"
    }
  ]
}
```

---

### DELETE /api/sessions/:sessionId
踢掉指定会话（需认证，仅自己的会话）

**响应:** `200` (data 为 null)

---

## 管理员模块

所有管理员接口使用 `adminOnly` 中间件，需要 `role = "admin"`。

### GET /api/admin/stats
获取服务器统计（需管理员）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "totalUsers": 0,
    "totalMessages": 0,
    "totalGroups": 0,
    "totalPosts": 0,
    "totalUploads": 0,
    "activeSessions": 0
  }
}
```

---

### GET /api/admin/users
获取所有用户列表（需管理员）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "name": "string", "role": "user" | "admin",
      "avatar": "string", "banned": 0 | 1, "bannedUntil": "datetime | null",
      "lastSeen": "datetime", "createdAt": "datetime"
    }
  ]
}
```

---

### PUT /api/admin/users/:id/role
修改用户角色（需管理员）

**请求体:** `{ "role": "user" | "admin" }`

**响应:** `200` (data 为 null)
**错误:** `400 INVALID_PARAMS` / `403 NOT_ADMIN`

---

### PUT /api/admin/users/:id/ban
封禁用户（需管理员）

**请求体:** `{ "duration": "1h" | "24h" | "7d" | "30d" | "forever" }`

**响应:** `200` (data 为 null)

---

### PUT /api/admin/users/:id/unban
解封用户（需管理员）

**响应:** `200` (data 为 null)

---

### GET /api/admin/sessions
获取所有活跃会话（需管理员）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "sessionId": "string", "userId": "string", "userName": "string",
      "device": "string", "remoteAddr": "string", "connected": true,
      "createdAt": "datetime"
    }
  ]
}
```

---

### DELETE /api/admin/sessions/:sessionId
强制踢掉任意会话（需管理员）

**响应:** `200` (data 为 null)

---

---

## 系统模块

### GET /api/system/config
获取系统配置（无需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "maxUploadSize": 33554432,
    "maxImageCount": 9,
    "supportedMessageTypes": ["TEXT", "IMAGE", "VIDEO", "FILE", "VOICE", "SYSTEM"],
    "supportedChannels": ["PUBLIC", "FRIENDS"],
    "serverVersion": "2.0.0"
  }
}
```

---

### GET /api/system/capabilities
获取服务器能力声明（无需认证，客户端可用此判断兼容性）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "messageEdit": true,
    "messageRevoke": true,
    "messageRevokeTimeout": 1800,
    "fileUpload": true,
    "maxUploadSize": 33554432,
    "timeline": true,
    "groups": true,
    "voiceCall": false,
    "videoCall": false,
    "webrtc": false,
    "serverVersion": "2.0.0"
  }
}
```

---

## 认证模块

### POST /api/auth/register
用户注册

**请求体:**
```json
{ "name": "string", "password": "string" }
```

**响应:** `200`
```json
{
  "success": true,
  "data": { "id": "string", "name": "string", "friendCode": "string" }
}
```
**错误:** `409 USER_EXISTS`

---

### POST /api/auth/login
用户登录

**请求体:**
```json
{ "name": "string", "password": "string" }
```

**响应:** `200`
```json
{
  "success": true,
  "data": { "id": "string", "name": "string", "token": "string", "friendCode": "string" }
}
```
**错误:** `401 AUTH_FAILED`

---

### GET /api/auth/me
获取当前用户信息（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "avatar": "string",
    "bio": "string", "friendCode": "string",
    "lastSeen": "datetime", "createdAt": "datetime"
  }
}
```

---

### PATCH /api/auth/profile
修改个人资料（需认证）

**请求体:** `{ "name"?: "string", "bio"?: "string", "avatar"?: "string", "password"?: "string" }`

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "bio": "string", "avatar": "string",
    "friendCode": "string", "lastSeen": "datetime", "createdAt": "datetime"
  }
}
```

---

### GET /api/users/:id
获取用户公开资料（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "avatar": "string",
    "bio": "string", "friendCode": "string",
    "lastSeen": "datetime", "createdAt": "datetime"
  }
}
```

---

## 社交模块

### POST /api/friends/add
添加好友（需认证）

**请求体:** `{ "friendCode": "string" }`

**响应:** `200`
```json
{
  "success": true,
  "data": { "friend": { "name": "string", "id": "string" } }
}
```
**错误:** `404 INVALID_CODE`

---

### GET /api/friends/list
获取好友列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "userId": "string", "userName": "string", "avatar": "string", "bio": "string", "friendCode": "string" }
  ]
}
```

---

### POST /api/friends/request
发送好友请求（需认证）

**请求体:** `{ "friendCode": "string" }`

**响应:** `200` (data 为 null)
**错误:** `404 INVALID_CODE` / `409 ALREADY_FRIENDS` / `409 REQUEST_PENDING`

---

### POST /api/friends/accept
接受好友请求（需认证）

**请求体:** `{ "requestId": "string" }`

**响应:** `200` (data 为 null)
**错误:** `404 REQUEST_NOT_FOUND`

---

### POST /api/friends/reject
拒绝好友请求（需认证）

**请求体:** `{ "requestId": "string" }`

**响应:** `200` (data 为 null)

---

### GET /api/friends/requests
获取好友请求列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "id": "string", "fromUserId": "string", "fromUserName": "string", "avatar": "string", "createdAt": "datetime" }
  ]
}
```

---

### POST /api/follow
关注用户（需认证）

**请求体:** `{ "followingId": "string" }`

**响应:** `200` (data 为 null)
**错误:** `404 USER_NOT_FOUND` / `409 ALREADY_FOLLOWING`

---

### DELETE /api/follow/:id
取消关注（需认证）

**响应:** `200` (data 为 null)

---

### GET /api/following
获取关注列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "userId": "string", "userName": "string", "avatar": "string", "bio": "string" }
  ]
}
```

---

## 聊天模块

### GET /api/conversations
获取会话列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string",
      "type": "PRIVATE" | "GROUP",
      "peer": { "id": "string", "name": "string", "avatar": "string" },
      "lastMessage": { "content": "string", "createdAt": "datetime" } | null,
      "unreadCount": 0,
      "muted": false,
      "pinned": false,
      "archived": false,
      "updatedAt": "datetime"
    }
  ]
}
```

---

### GET /api/conversations/:id
获取单个会话详情（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string",
    "type": "PRIVATE" | "GROUP",
    "peer": { "id": "string", "name": "string", "avatar": "string" },
    "lastMessage": { "content": "string", "createdAt": "datetime" } | null,
    "unreadCount": 0,
    "muted": false,
    "pinned": false,
    "archived": false,
    "updatedAt": "datetime"
  }
}
```
**错误:** `404 CONVERSATION_NOT_FOUND`

---

### PATCH /api/conversations/:id
更新会话设置（需认证）

**请求体:**
```json
{
  "muted"?: boolean,
  "pinned"?: boolean,
  "archived"?: boolean,
  "unread"?: number,
  "lastReadMessageId"?: "string"
}
```

**响应:** `200` (data 为 null)

会触发 `conversation_updated` 事件通知其他设备。

**错误:** `400 NO_CHANGES`

---

### POST /api/conversations/read
标记会话已读（需认证，兼容旧版）

**请求体:** `{ "conversationId": "string" }`

**响应:** `200` (data 为 null)

> 推荐使用 `PATCH /api/conversations/:id` + `{ "lastReadMessageId": "..." }`

---

### POST /api/messages
发送消息（需认证）

**请求体:**
```json
{
  "conversationId": "string",
  "content": "string",
  "messageType": "TEXT" | "IMAGE" | "VIDEO" | "FILE" | "VOICE" | "SYSTEM",
  "meta": {},
  "replyToId"?: "string"
}
```

**响应:** `200`
```json
{
  "success": true,
  "data": { "msgId": "string" }
}
```

---

### GET /api/messages/:conversationId
获取聊天历史（需认证）

**查询参数:** `limit`（默认30）, `lastId`（分页游标）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string",
      "conversationId": "string",
      "senderId": "string",
      "content": "string",
      "messageType": "TEXT",
      "meta": {},
      "replyToId": "string | null",
      "editedAt": "datetime | null",
      "deletedAt": "datetime | null",
      "createdAt": "datetime",
      "sender": { "id": "string", "name": "string", "avatar": "string" }
    }
  ]
}
```

---

### POST /api/messages/:id/edit
编辑消息（需认证，仅自己）

**请求体:** `{ "content": "string" }`

**响应:** `200` (data 为 null)

---

### DELETE /api/messages/:id
删除消息（需认证，仅自己，软删除）

**响应:** `200` (data 为 null)

---

### POST /api/messages/:id/revoke
撤回消息（需认证，仅自己，30分钟内，硬删除）

**响应:** `200` (data 为 null)

---

## 文件上传

### POST /api/upload
上传文件（需认证，multipart/form-data）

**请求:** `file` 字段，最大 32MB，不限文件类型

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "url": "/uploads/xxx.ext",
    "name": "原始文件名",
    "mime": "image/png",
    "size": 123456,
    "sha256": "string"
  }
}
```

---

## 群组管理模块

### POST /api/groups/create
创建群组（需认证）

**请求体:** `{ "name": "string", "avatar"?: "string", "memberIds": ["string"] }`

**响应:** `200`
```json
{
  "success": true,
  "data": { "id": "string", "name": "string", "groupCode": "string", "avatar": "string" }
}
```

---

### POST /api/groups/join
加入群组（需认证）

**请求体:** `{ "groupCode": "string" }`

**响应:** `200`
```json
{
  "success": true,
  "data": { "groupName": "string", "groupId": "string" }
}
```

---

### PATCH /api/groups/:groupId/name
更新群组名称（需认证，仅管理员/群主）

**请求体:** `{ "name": "string" }`

**响应:** `200` (data 为 null)

---

### PATCH /api/groups/:groupId/role
修改群成员角色（需认证，仅群主/管理员）

**请求体:** `{ "userId": "string", "role": "ADMIN" | "MEMBER" }`

**响应:** `200` (data 为 null)
**错误:** `403 NOT_OWNER`

---

### POST /api/groups/leave
退出群组（需认证）

**请求体:** `{ "groupId": "string" }`

**响应:** `200` (data 为 null)

---

### POST /api/groups/destroy
解散群组（需认证，仅群主）

**请求体:** `{ "groupId": "string" }`

**响应:** `200` (data 为 null)

---

### POST /api/groups/kick
踢人（需认证，仅管理员/群主）

**请求体:** `{ "groupId": "string", "targetUserId": "string" }`

**响应:** `200` (data 为 null)

---

### GET /api/groups/:groupId
获取群组信息（需认证，仅群成员）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "groupCode": "string",
    "announcement": "string", "createdAt": "datetime", "role": "OWNER"|"ADMIN"|"MEMBER"
  }
}
```

---

### GET /api/groups/:groupId/members
获取群成员列表（需认证，仅群成员）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "userId": "string", "userName": "string", "avatar": "string", "bio": "string", "role": "OWNER"|"ADMIN"|"MEMBER" }
  ]
}
```

---

### PATCH /api/groups/:groupId/announcement
更新群公告（需认证，仅管理员/群主）

**请求体:** `{ "announcement": "string" }`

**响应:** `200`
```json
{
  "success": true,
  "data": { "groupId": "string", "announcement": "string" }
}
```

---

## Timeline 模块

### POST /api/posts
发布帖子（需认证）

**请求体:**
```json
{
  "content": "string",
  "images"?: ["string"],
  "video"?: "string",
  "channel"?: "PUBLIC" | "FRIENDS" | "USER:xxx" | "GROUP:xxx",
  "replyToPostId"?: "string"
}
```

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "userId": "string", "userName": "string", "avatar": "string",
    "content": "string", "images": ["string"], "video": "string",
    "channel": "string", "replyToPostId": "string",
    "likesCount": 0, "commentsCount": 0, "liked": false, "createdAt": "datetime"
  }
}
```

---

### GET /api/timeline
获取时间线（需认证）

**查询参数:**
- `channel` — `PUBLIC`, `FRIENDS`, `FOLLOWING`, `USER:xxx`, `GROUP:xxx`, 留空为综合
- `sort` — `latest`（默认）, `hot`（按热度：点赞+评论数）
- `limit` — 默认 20
- `lastId` — 分页游标

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "userId": "string", "userName": "string", "avatar": "string",
      "content": "string", "images": ["string"], "video": "string",
      "channel": "string", "replyToPostId": "string",
      "likesCount": 0, "commentsCount": 0,
      "liked": false, "createdAt": "datetime"
    }
  ]
}
```

---

### DELETE /api/posts/:id
删除帖子（需认证，仅自己）

**响应:** `200` (data 为 null)

---

### POST /api/posts/:id/like
点赞/取消点赞（需认证，toggle）

**响应:** `200`
```json
{ "success": true, "data": { "liked": true } }
```

---

### GET /api/posts/:id/comments
获取评论列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "userId": "string", "userName": "string",
      "avatar": "string", "content": "string",
      "replyToCommentId": "string | null", "createdAt": "datetime"
    }
  ]
}
```

---

### POST /api/posts/:id/comments
发表评论（需认证）

**请求体:** `{ "content": "string", "replyToCommentId"?: "string" }`

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "userId": "string", "userName": "string",
    "avatar": "string", "content": "string",
    "replyToCommentId": "string | null", "createdAt": "datetime"
  }
}
```

---

### GET /api/users/:id/posts
获取用户帖子列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "userId": "string", "userName": "string", "avatar": "string",
      "content": "string", "images": ["string"], "video": "string",
      "channel": "string", "likesCount": 0, "commentsCount": 0, "createdAt": "datetime"
    }
  ]
}
```

---

## 搜索模块

### GET /api/search
统一搜索入口（需认证）

**查询参数:**
- `type` — `USER`（默认）, `GROUP`, `POST`, `MESSAGE`
- `q` — 搜索关键词（必填）
- `limit` — 默认 20，最大 50
- `conversationId` — 仅 `MESSAGE` 类型有效，指定会话范围

**示例:**
```
GET /api/search?type=USER&q=alice
GET /api/search?type=GROUP&q=Minecraft
GET /api/search?type=POST&q=hello
GET /api/search?type=MESSAGE&q=hello&conversationId=xxx
```

**USER 响应:**
```json
{
  "success": true,
  "data": [
    { "id": "string", "name": "string", "avatar": "string", "bio": "string", "friendCode": "string" }
  ]
}
```

**GROUP 响应:**
```json
{
  "success": true,
  "data": [
    { "id": "string", "name": "string", "groupCode": "string", "avatar": "string", "createdAt": "datetime" }
  ]
}
```

**POST 响应:**
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "userId": "string", "userName": "string", "avatar": "string",
      "content": "string", "images": ["string"], "video": "string",
      "channel": "string", "likesCount": 0, "commentsCount": 0,
      "liked": false, "createdAt": "datetime"
    }
  ]
}
```

**MESSAGE 响应:**
```json
{
  "success": true,
  "data": [
    {
      "id": "string", "conversationId": "string", "senderId": "string",
      "content": "string", "createdAt": "datetime",
      "sender": { "id": "string", "name": "string", "avatar": "string" }
    }
  ]
}
```

---

## WebSocket

### 连接
```
ws://0.0.0.0:3000
ws://0.0.0.0:3000/ws
```
两个路径均可连接。

### 格式
所有消息采用统一格式：
```json
{ "event": "事件名", "data": { ... } }
```

客户端发送和接收使用相同格式。

### 认证
连接后发送:
```json
{
  "event": "auth",
  "data": { "token": "string" }
}
```

### 客户端可发送事件

| event | 说明 | data |
|-------|------|------|
| `auth` | 认证 | `{ "token": "string" }` |
| `message` | 发送消息（带 ACK） | `{ "clientMsgId": "string", "conversationId": "string", "content": "string" }` |
| `typing` | 输入状态 | `{ "targetId": "string" }` |
| `read` | 标记已读 | `{ "conversationId": "string" }` |

### 服务端推送事件

#### new_message
```json
{
  "event": "new_message",
  "data": {
    "id": "string", "conversationId": "string", "senderId": "string",
    "content": "string", "messageType": "TEXT",
    "meta": {},
    "replyToId": "string | null",
    "createdAt": "datetime",
    "sender": { "id": "string", "name": "string", "avatar": "string" }
  }
}
```

#### message_ack
```json
{
  "event": "message_ack",
  "data": { "clientMsgId": "string", "msgId": "string", "createdAt": "datetime" }
}
```

#### conversation_updated
会话设置变更时触发（pin/mute/archive/read），用于多设备同步。
```json
{
  "event": "conversation_updated",
  "data": { "conversationId": "string" }
}
```

#### typing
```json
{
  "event": "typing",
  "data": { "senderId": "string", "senderName": "string" }
}
```

#### group_destroyed
```json
{
  "event": "group_destroyed",
  "data": { "groupId": "string" }
}
```

#### friend_request
```json
{
  "event": "friend_request",
  "data": { "from": { "id": "string", "name": "string", "avatar": "string" } }
}
```

#### friend_accepted
```json
{
  "event": "friend_accepted",
  "data": { "byUserId": "string", "byUserName": "string" }
}
```

#### message_revoked
```json
{
  "event": "message_revoked",
  "data": { "msgId": "string", "senderId": "string", "senderName": "string", "revokedAt": "datetime" }
}
```

#### message_deleted
```json
{
  "event": "message_deleted",
  "data": { "msgId": "string", "deletedAt": "datetime" }
}
```

#### message_edited
```json
{
  "event": "message_edited",
  "data": { "msgId": "string", "content": "string", "editedAt": "datetime" }
}
```

#### user_status
```json
{
  "event": "user_status",
  "data": { "userId": "string", "online": true }
}
```

#### read_receipt
```json
{
  "event": "read_receipt",
  "data": { "conversationId": "string", "userId": "string", "readAt": "datetime" }
}
```

#### new_comment
```json
{
  "event": "new_comment",
  "data": { "postId": "string", "comment": { "id": "string", "userId": "string", "userName": "string", "content": "string", "createdAt": "datetime" } }
}
```

#### new_like
```json
{
  "event": "new_like",
  "data": { "postId": "string", "userId": "string", "userName": "string" }
}
```

#### group_name_updated
```json
{
  "event": "group_name_updated",
  "data": { "groupId": "string", "name": "string" }
}
```

#### group_announcement_updated
```json
{
  "event": "group_announcement_updated",
  "data": { "groupId": "string", "announcement": "string" }
}
```

#### disconnect
```json
{
  "event": "disconnect",
  "data": { "reason": "string" }
}
```

### 离线消息
用户上线时自动同步离线期间收到的消息，同步完成后自动删除。
