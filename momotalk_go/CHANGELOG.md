# MoMoTalk Changelog

## v2.0.0 (2026-07-02)

### 新增功能

#### Go 后端重写
- 从 Node.js/Express + Prisma 重写为纯 Go，单二进制部署
- SQLite 数据库 + WAL 模式
- JWT 认证（30天有效期）
- WebSocket 实时消息推送 + 离线消息同步
- CORS 中间件支持跨域

#### 文件上传
- `POST /api/upload` — multipart 文件上传，最大 32MB
- 静态文件服务 `/uploads/` 路径
- 支持图片/文件类型

#### 消息撤回
- `DELETE /api/messages/:id/revoke` — 30分钟内可撤回
- WebSocket 广播 `message_revoked` 事件
- 仅限撤回自己发送的消息

#### 好友请求确认系统
- `POST /api/friends/request` — 发送好友请求（替代原来的单向添加）
- `POST /api/friends/accept` — 接受好友请求
- `POST /api/friends/reject` — 拒绝好友请求
- `GET /api/friends/requests` — 获取待处理请求列表
- WebSocket 推送 `friend_request` 和 `friend_accepted` 事件

#### Typing 指示器
- WebSocket `typing` 事件透传
- 客户端发送 `{type:"typing", targetId, chatType}`
- 接收方收到 `{type:"typing", senderId, chatType}`

#### 在线状态
- 用户上线时广播 `presence` 事件给所有好友
- 用户离线时广播 `presence` 事件
- 联系人列表可显示在线绿点

#### Timeline 社交功能
- `POST /api/posts` — 发布帖子（支持 Markdown 文本 + 图片）
- `GET /api/timeline` — 获取时间线（好友 + 自己的帖子），支持分页
- `POST /api/posts/:id/like` — 点赞/取消点赞（toggle）
- `GET/POST /api/posts/:id/comments` — 获取/发表评论
- `DELETE /api/posts/:id` — 删除自己的帖子
- `GET /api/users/:id/posts` — 获取某用户的帖子
- 数据库新表：`posts`、`post_likes`、`post_comments`

#### 消息分页
- `GET /api/history/:targetId` 支持 `lastId` 参数做 cursor 分页
- 按时间倒序返回，前端可上拉加载更多

### Bug 修复

#### QML 前端
- **群聊全部失效**：`loadHistory`/`sendMessage`/`markAsRead` 硬编码 `type=PRIVATE`，已改为根据 `window.currentChatType` 动态传值

#### Flutter 前端
- **管理员标识错误**：`role == 'OWNER'` 改为 `role == 'ADMIN'`（匹配服务端返回值）
- **打开聊天不标记已读**：添加 `_markAsRead()` 方法，在 `onUserSelected` 中调用
- **WebSocket 断线无重连**：`onDone` 回调中添加 3 秒延迟重连逻辑
- **Import 路径错误**：`../models/` 改为 `models/`（包内相对路径）
- **chat_page.dart 语法错误**：`didUpdateWidget` 缺少闭合括号
- **注册页面未接入**：实现注册页面导航逻辑

#### Go 后端
- **重复路由处理器**：移除重复的 `PATCH /api/auth/profile` 和 `GET /api/groups/:groupId/members`
- **WebSocket 消息格式**：`handleGetHistory` 支持 `lastId` cursor 分页

### API 端点汇总

| 端点 | 方法 | 说明 |
|------|------|------|
| `/api/auth/register` | POST | 用户注册 |
| `/api/auth/login` | POST | 用户登录 |
| `/api/auth/me` | GET | 自动登录校验 |
| `/api/auth/profile` | PATCH | 修改个人资料 |
| `/api/friends/add` | POST | 添加好友（单向） |
| `/api/friends/list` | GET | 获取好友列表 |
| `/api/friends/request` | POST | 发送好友请求 |
| `/api/friends/accept` | POST | 接受好友请求 |
| `/api/friends/reject` | POST | 拒绝好友请求 |
| `/api/friends/requests` | GET | 获取待处理请求 |
| `/api/user/:id` | GET | 获取用户资料 |
| `/api/chat/send` | POST | 发送消息 |
| `/api/conversations` | GET | 获取会话列表 |
| `/api/conversations/read` | POST | 标记会话已读 |
| `/api/history/:targetId` | GET | 获取聊天历史（支持分页） |
| `/api/messages/:id/revoke` | DELETE | 撤回消息 |
| `/api/upload` | POST | 文件上传 |
| `/api/groups/create` | POST | 创建群组 |
| `/api/groups/destroy` | POST | 解散群组 |
| `/api/groups/join` | POST | 加入群组 |
| `/api/groups/leave` | POST | 退出群组 |
| `/api/groups/kick` | POST | 移除群成员 |
| `/api/groups/:groupId` | GET | 获取群组信息 |
| `/api/groups/:groupId/members` | GET | 获取群成员 |
| `/api/groups/:groupId/announcement` | PATCH | 更新群公告 |
| `/api/posts` | POST | 发布帖子 |
| `/api/posts/:id` | DELETE | 删除帖子 |
| `/api/posts/:id/like` | POST | 点赞/取消 |
| `/api/posts/:id/comments` | GET/POST | 评论 |
| `/api/timeline` | GET | 获取时间线 |
| `/api/users/:id/posts` | GET | 获取用户帖子 |

### WebSocket 协议

| 事件类型 | 方向 | 说明 |
|----------|------|------|
| `auth` | 客户端→服务端 | 认证（连接后发送 token） |
| `new_message` | 服务端→客户端 | 新消息推送 |
| `group_destroyed` | 服务端→客户端 | 群组解散通知 |
| `typing` | 双向 | 输入状态指示器 |
| `presence` | 服务端→客户端 | 在线状态变化 |
| `message_revoked` | 服务端→客户端 | 消息撤回通知 |
| `friend_request` | 服务端→客户端 | 好友请求通知 |
| `friend_accepted` | 服务端→客户端 | 好友请求被接受 |

### 技术栈

- **后端**: Go 1.26 + SQLite + gorilla/websocket + golang-jwt
- **Flutter 前端**: Flutter 3.38 + Dart 3.10 + Provider
- **QML 前端**: Qt 6.7 + QML + CMake
- **构建**: Go 单二进制、Flutter cross-platform、QML cross-platform

### 数据库表

| 表名 | 说明 |
|------|------|
| `users` | 用户表 |
| `contacts` | 好友关系 |
| `messages` | 私聊消息 |
| `group_messages` | 群聊消息 |
| `groups_table` | 群组 |
| `group_members` | 群成员 |
| `conversations` | 会话列表 |
| `offline_messages` | 离线消息队列 |
| `friend_requests` | 好友请求 |
| `posts` | Timeline 帖子 |
| `post_likes` | 帖子点赞 |
| `post_comments` | 帖子评论 |
