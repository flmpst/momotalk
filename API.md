# MoMoTalk API 文档

## 统一响应格式

**成功响应：**
```json
{ "success": true, "data": { ... } }
```

**错误响应：**
```json
{ "success": false, "error": { "code": "ERROR_CODE", "message": "描述" } }
```

## 错误码速查

| HTTP | 错误码 | 说明 |
|------|--------|------|
| 400 | INVALID_PARAMS | 参数格式错误 |
| 400 | INVALID_NAME | 用户名无效（空或超长） |
| 400 | INVALID_BIO | 个性签名超长（max 200） |
| 400 | INVALID_ANNOUNCEMENT | 群公告超长（max 1000） |
| 400 | INVALID_UPLOAD | 上传表单解析失败 |
| 400 | INVALID_FILE | 无法读取文件头 |
| 400 | FILE_TYPE_NOT_ALLOWED | 文件扩展名不允许 |
| 400 | FILE_TYPE_MISMATCH | 文件内容与扩展名不匹配 |
| 400 | NO_CHANGES | 没有修改 |
| 400 | REVOKE_TIMEOUT | 撤回超时（30分钟） |
| 400 | EMPTY_CONTENT | 内容为空 |
| 400 | CONTENT_TOO_LONG | 内容超长（消息/帖子 max 5000） |
| 400 | NO_FILE | 未选择文件 |
| 400 | WEAK_PASSWORD | 密码强度不足（至少8位，需含字母和数字） |
| 400 | NEED_CURRENT_PASSWORD | 修改密码需要当前密码 |
| 400 | SELF_ROLE | 不能修改自己的角色 |
| 400 | SELF_BAN | 不能封禁自己 |
| 401 | UNAUTHORIZED | 未提供认证令牌 |
| 401 | INVALID_TOKEN | 令牌无效或已过期 |
| 401 | TOKEN_REVOKED | 令牌已被撤销 |
| 401 | AUTH_FAILED | 用户名或密码错误 |
| 403 | BANNED | 账号被封禁 |
| 403 | FORBIDDEN | 需要管理员权限 |
| 403 | NOT_MESSAGE_OWNER | 只能操作自己的消息 |
| 403 | NOT_POST_OWNER | 只能操作自己的帖子 |
| 403 | NOT_OWNER | 只有群主才能执行 |
| 403 | NOT_ADMIN | 权限不足（需管理员/群主） |
| 403 | NOT_GROUP_MEMBER | 不是群成员 |
| 404 | USER_NOT_FOUND | 用户不存在 |
| 404 | GROUP_NOT_FOUND | 群组不存在 |
| 404 | POST_NOT_FOUND | 帖子不存在 |
| 404 | CONVERSATION_NOT_FOUND | 会话不存在 |
| 404 | REQUEST_NOT_FOUND | 请求不存在或已处理 |
| 404 | INVALID_CODE | 邀请码无效 |
| 404 | SESSION_NOT_FOUND | 会话不存在 |
| 405 | METHOD_NOT_ALLOWED | HTTP 方法不支持 |
| 409 | USER_EXISTS | 用户名已存在 |
| 409 | ALREADY_FRIENDS | 已是好友 |
| 409 | ALREADY_FOLLOWING | 已关注 |
| 409 | REQUEST_PENDING | 请求已发送 |
| 409 | ALREADY_MEMBER | 已在群内 |
| 429 | RATE_LIMITED | 请求频率过高 |
| 500 | INTERNAL_ERROR | 服务器内部错误 |

## 认证方式

所有需认证接口在请求头携带 JWT Token：
```
Authorization: Bearer {token}
```
Token 有效期 30 天。

**未认证错误响应：**
- **无 Token 或格式错误：** `401` `{ "success": false, "error": { "code": "UNAUTHORIZED", "message": "missing or invalid authorization header" } }`
- **Token 过期或无效：** `401` `{ "success": false, "error": { "code": "INVALID_TOKEN", "message": "token expired or invalid" } }`
- **Token 已被撤销（kickSession/踢设备后）：** `401` `{ "success": false, "error": { "code": "TOKEN_REVOKED", "message": "token has been revoked" } }`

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
    "supportedMessageTypes": ["TEXT","IMAGE","VIDEO","FILE","VOICE","SYSTEM"],
    "supportedChannels": ["PUBLIC","FRIENDS"],
    "serverVersion": "2.0.0"
  }
}
```

### GET /api/system/capabilities
获取服务端支持的功能列表（无需认证）

**响应:** `200`
```json
{
  "data": {
    "features": {
      "timeline": true,
      "groups": true,
      "voice": false,
      "messageEdit": true,
      "messageRevoke": true,
      "messageDelete": true,
      "messageForward": true,
      "messageSearch": true,
      "friendSystem": true,
      "followSystem": true,
      "admin": true,
      "multiDevice": true,
      "readReceipts": true,
      "fileUpload": true,
      "imageUpload": true,
      "videoUpload": true
    }
  }
}
```

---

## 认证模块

### POST /api/auth/register
用户注册

**请求体:**
```json
{
  "name": "string",
  "password": "string"
}
```

**响应:** `201`
```json
{
  "success": true,
  "data": { "id": "string", "name": "string", "friendCode": "string", "role": "user"|"admin" }
}
```
**说明:** 密码至少 8 位，需包含字母和数字。用户名最长 32 字符。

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
  "data": {
    "id": "string", "name": "string", "token": "string",
    "friendCode": "string", "role": "user"|"admin"
  }
}
```
**错误:** `401 AUTH_FAILED`, `403 BANNED`

---

### GET /api/auth/me
获取当前用户信息（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "avatar": "string", "bio": "string",
    "friendCode": "string", "role": "user"|"admin",
    "banned": false, "bannedUntil": "datetime | null",
    "lastSeen": "datetime", "createdAt": "datetime"
  }
}
```

---

### PATCH /api/auth/profile
修改个人资料（需认证）

**请求体:**
```json
{
  "name"?: "string",
  "bio"?: "string",
  "avatar"?: "string",
  "password"?: "string",
  "currentPassword"?: "string"
}
```
**说明:** 修改密码时必须同时提供 `currentPassword` 进行验证。用户名最长 32 字符，个性签名最长 200 字符。

**响应:** `200` (返回完整用户信息)

**错误:** `400 NO_CHANGES`, `400 NEED_CURRENT_PASSWORD`, `403 WRONG_PASSWORD`, `400 WEAK_PASSWORD`

---

### GET /api/users/:id
获取用户公开资料（需认证）

**响应:** `200` (同上 /me 的 data 结构，不含 password)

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

## 社交模块

### POST /api/friends/add
添加好友（需认证）

**请求体:** `{ "friendCode": "string" }`

**响应:** `200` `{ "friend": { "name": "string", "id": "string" } }`

---

### GET /api/friends/list
获取好友列表（需认证）

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "userId": "string", "userName": "string", "avatar": "string", "bio": "string", "friendCode": "string", "conversationId": "string" }
  ]
}
```

---

### POST /api/friends/request
发送好友请求（需认证）

**请求体:** `{ "friendCode": "string" }`

**响应:** `200` | 错误: `404 INVALID_CODE`, `409 ALREADY_FRIENDS`, `409 REQUEST_PENDING`

---

### POST /api/friends/accept
接受好友请求（需认证）

**请求体:** `{ "requestId": "string" }`

**响应:** `200`

---

### POST /api/friends/reject
拒绝好友请求（需认证）

**请求体:** `{ "requestId": "string" }`

**响应:** `200`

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

**响应:** `200` | 错误: `404 USER_NOT_FOUND`, `409 ALREADY_FOLLOWING`

---

### DELETE /api/follow/:id
取消关注（需认证）

**响应:** `200`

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
      "id": "string", "type": "PRIVATE"|"GROUP",
      "peer": { "id": "string", "name": "string", "avatar": "string" },
      "lastMessage": { "content": "string", "createdAt": "datetime" } | null,
      "unreadCount": 0, "muted": false, "pinned": false, "archived": false,
      "updatedAt": "datetime"
    }
  ]
}
```

---

### GET /api/conversations/:id
获取单个会话详情（需认证）

**响应:** `200` (同上单个)

---

### PATCH /api/conversations/:id
更新会话设置（需认证）

**请求体:** `{ "muted"?: boolean, "pinned"?: boolean, "archived"?: boolean, "unread"?: number, "lastReadMessageId"?: "string" }`

**响应:** `200` (触发 `conversation_updated` WS 事件)


---

### POST /api/messages
发送消息（需认证）

**请求体:**
```json
{
  "conversationId": "string",
  "content": "string",
  "messageType": "TEXT"|"IMAGE"|"VIDEO"|"FILE"|"VOICE"|"SYSTEM",
  "meta": {},
  "replyToId"?: "string"
}
```

**响应:** `200` `{ "msgId": "string" }`

**错误:** `400 CONTENT_TOO_LONG`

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
      "id": "string", "conversationId": "string", "senderId": "string",
      "content": "string", "messageType": "TEXT", "meta": {},
      "replyToId": "string|null", "editedAt": "datetime|null", "deletedAt": "datetime|null",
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

**响应:** `200`

---

### DELETE /api/messages/:id
删除消息（需认证，仅自己，软删除）

**响应:** `200`

---

### POST /api/messages/:id/revoke
撤回消息（需认证，仅自己，30分钟内，硬删除）

**响应:** `200`

---

## 文件上传

### POST /api/upload
上传文件（需认证，multipart/form-data）

**请求:** `file` 字段，最大 32MB

**允许的文件类型：**
- 图片：`.jpg` `.jpeg` `.png` `.gif` `.webp`
- 视频：`.mp4` `.mov` `.avi` `.mkv`
- 音频：`.mp3` `.wav` `.ogg`
- 文档：`.pdf` `.doc` `.docx` `.txt` `.zip`

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "url": "/uploads/xxx.ext", "name": "文件名",
    "mime": "image/png", "size": 123456, "sha256": "string"
  }
}
```

**错误:** `400 FILE_TYPE_NOT_ALLOWED`, `400 FILE_TYPE_MISMATCH`, `400 INVALID_FILE`

---

## 群组管理模块

### POST /api/groups/create
创建群组（需认证）

**请求体:** `{ "name": "string", "avatar"?: "string", "memberIds": ["string"] }`

**响应:** `200` `{ "id": "string", "name": "string", "groupCode": "GROUP-XXXXXX", "avatar": "string" }`

**说明:** 群名最长 32 字符。创建者自动成为 OWNER。

---

### POST /api/groups/join
加入群组（需认证）

**请求体:** `{ "groupCode": "string" }`

**响应:** `200` `{ "groupName": "string", "groupId": "string" }`

---

### POST /api/groups/leave
退出群组（需认证）

**请求体:** `{ "groupId": "string" }`

**响应:** `200`

---

### POST /api/groups/destroy
解散群组（需认证，仅群主）

**请求体:** `{ "groupId": "string" }`

**响应:** `200`

**说明:** 会删除该群的所有会话、消息、成员记录。广播 `group_destroyed` WS 事件。

---

### POST /api/groups/kick
踢人（需认证，仅管理员/群主）

**请求体:** `{ "groupId": "string", "targetUserId": "string" }`

**响应:** `200`

---

### GET /api/groups/:groupId
获取群组信息（需认证，仅群成员）

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "id": "string", "name": "string", "groupCode": "string",
    "announcement": "string", "createdAt": "datetime",
    "role": "OWNER"|"ADMIN"|"MEMBER"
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

**响应:** `200` `{ "groupId": "string", "announcement": "string" }`

**说明:** 公告最长 1000 字符。

---

### PATCH /api/groups/:groupId/role
修改群成员角色（需认证，仅群主）

**请求体:** `{ "targetUserId": "string", "role": "ADMIN"|"MEMBER" }`

**响应:** `200` `{ "groupId": "string", "targetUserId": "string", "role": "string" }`

**错误:** `400 SELF_ROLE`, `404 USER_NOT_FOUND`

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
  "channel"?: "PUBLIC"|"FRIENDS"|"USER:xxx"|"GROUP:xxx",
  "replyToPostId"?: "string"
}
```

**响应:** `200` (完整帖子对象)

**说明:** content、images、video 至少提供一项。content 最长 5000 字符。

---

### GET /api/timeline
获取时间线（需认证）

**查询参数:** `channel`, `sort` (latest/hot), `limit` (默认20), `lastId`

**说明:** channel 可选值：`PUBLIC`（公共）、`FRIENDS`（好友）、`FOLLOWING`（关注的人）、`USER:xxx`（某用户）、`GROUP:xxx`（某群组），不传则返回公共+好友+关注+自己的帖子。

**响应:** `200` (帖子数组)

---

### DELETE /api/posts/:id
删除帖子（需认证，仅自己）

**响应:** `200`

---

### POST /api/posts/:id/like
点赞/取消点赞（需认证，toggle）

**响应:** `200` `{ "liked": true|false }`

---

### GET /api/posts/:id/comments
获取评论列表（需认证）

**响应:** `200` (评论数组)

---

### POST /api/posts/:id/comments
发表评论（需认证）

**请求体:** `{ "content": "string", "replyToCommentId"?: "string" }`

**响应:** `200` (完整评论)

**说明:** 评论最长 2000 字符。

---

## 搜索模块

### GET /api/search
统一搜索入口（需认证）

**查询参数:** `type` (USER|GROUP|POST|MESSAGE), `q` (必填), `limit` (最大50, 默认20), `conversationId`（仅 MESSAGE 类型时使用）

**响应:** `200` (按类型返回对应结构)

---

## 管理员模块（需 admin 角色）

### GET /api/admin/stats
服务器统计

**响应:** `200`
```json
{
  "success": true,
  "data": {
    "users": 10, "posts": 42, "groups": 3, "messages": 1280, "online": 5,
    "version": "2.0.0"
  }
}
```

---

### GET /api/admin/users
用户列表（按注册时间倒序）

**响应:** `200` (User 数组，含 role/banned/bannedUntil)

---

### PUT /api/admin/users/:id/role
修改用户角色

**请求体:** `{ "role": "user"|"admin" }`

**响应:** `200` `{ "userId": "string", "role": "string" }`
**错误:** `400 SELF_ROLE` (不能改自己的角色)

---

### PUT /api/admin/users/:id/ban
封禁用户

**请求体:** `{ "duration"?: "1h"|"24h"|"7d"|"30d" }` (不传则永久)

**响应:** `200` `{ "userId": "string", "banned": true, "bannedUntil": "datetime|null" }`
**说明:** 封禁时会踢掉该用户所有 WS 连接。永久封禁会删除该用户的私聊会话。

---

### PUT /api/admin/users/:id/unban
解封用户

**响应:** `200` `{ "userId": "string", "banned": false }`

---

### GET /api/admin/sessions
查看所有在线会话

**响应:** `200`
```json
{
  "success": true,
  "data": [
    { "id": "string", "userId": "string", "device": "pc"|"phone"|"pad"|"unknown",
      "connected": "datetime", "remoteAddr": "string" }
  ]
}
```

### DELETE /api/admin/sessions/:id
强制踢掉任意会话（需管理员权限）

**响应:** `200` `{ "kicked": true }`

---

## 会话管理模块

### GET /api/sessions
查看自己的登录设备

**响应:** `200` (同上 admin/sessions，但只返回当前用户的)

---

### DELETE /api/sessions/:id
踢掉指定设备（仅自己的会话）

**响应:** `200` `{ "kicked": true }`

---

## 环境变量

| 变量 | 默认值 | 说明 |
|------|--------|------|
| `PORT` | `3000` | 监听端口 |
| `JWT_SECRET` | 自动生成(32B hex) | JWT 签名密钥 |
| `CORS_ORIGIN` | `*` | 跨域来源 |
| `BCRYPT_COST` | `12` | bcrypt 哈希成本 (4-20) |
| `ADMIN_USER` | - | 首次启动时自动创建管理员账号的用户名 |
| `ADMIN_PASSWORD` | - | 管理员密码（>=8字符）。仅首次初始化数据库时生效；数据库已有管理员后将被忽略 |
| `TLS_CERT` | - | TLS 证书路径 |
| `TLS_KEY` | - | TLS 私钥路径 |

---

## WebSocket

### 连接
```
ws://host:3000
ws://host:3000/ws
```

### 格式
```json
{ "event": "事件名", "data": { ... } }
```

### 认证
连接后立即发送:
```json
{
  "event": "auth",
  "data": { "token": "string", "device": "pc"|"phone"|"pad"|"unknown" }
}
```
`device` 字段用于多设备管理：同类型新连接会自动踢掉旧连接。每个用户最多 10 个 WS 会话。

### 限制
- 单条消息最大 64KB
- 写入速率 30 条/秒
- 每用户最多 10 个会话

### 客户端可发送事件

| event | 说明 | data |
|-------|------|------|
| `auth` | 认证（含 device） | `{ "token": "string", "device": "string" }` |
| `message` | 发送消息 | `{ "clientMsgId": "string", "conversationId": "string", "content": "string" }` |
| `typing` | 输入状态 | `{ "targetId": "string" }` |
| `read` | 标记已读 | `{ "conversationId": "string" }` |

### 服务端推送事件

| event | 说明 | data 关键字段 |
|-------|------|---------------|
| `new_message` | 新消息 | id, conversationId, senderId, content, messageType, meta, createdAt, sender |
| `message_ack` | 发送确认 | clientMsgId, msgId, createdAt |
| `message_edited` | 消息编辑 | msgId, content, editedAt |
| `message_deleted` | 消息删除 | msgId, deletedAt |
| `message_revoked` | 消息撤回 | msgId, senderId, senderName, revokedAt |
| `conversation_updated` | 会话更新 | conversationId |
| `read_receipt` | 已读回执 | conversationId, readerId, readAt |
| `typing` | 输入中 | senderId, senderName |
| `friend_request` | 好友请求 | from: { id, name, avatar } |
| `friend_accepted` | 好友接受 | byUserId, byUserName |
| `user_status` | 用户在线状态 | userId, online |
| `new_like` | 点赞 | postId, userId, userName |
| `new_comment` | 评论 | postId, comment: { id, userId, userName, avatar, content, createdAt } |
| `group_destroyed` | 群组解散 | groupId |
| `disconnect` | 强制断开 | reason: "session_replaced" \| "kicked" |
| `error` | 错误 | reason: "banned" \| "token revoked" \| "too many sessions" |

### 离线消息
用户上线时自动同步离线期间收到的消息，同步成功后自动删除。
