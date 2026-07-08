# MoMoTalk

A real-time chat application with social features (timeline/posts). Monorepo containing a Go backend, Flutter client (cross-platform), and legacy QML client.

## Architecture

```
momotalk_go/       — Go HTTP/WS server (single binary, SQLite)
momotalk_flutter/  — Flutter client (Windows, Android, Web)
momotalk_qml/      — Legacy Qt6 QML client (Linux desktop)
```

**Go backend** is the single source of truth for all API logic. Both clients consume the same REST + WebSocket API.

## Quick Start

### Backend

```powershell
cd momotalk_go
rm -Force momotalk.db*
& "C:\Program Files\Go\bin\go.exe" build -o momotalk_server.exe .
./momotalk_server
```

### Flutter Client

```powershell
cd momotalk_flutter
flutter run -d windows   # Desktop
flutter run -d chrome    # Web
flutter run -d android   # Android device/emulator
```

### QML Client (Linux)

```bash
cd momotalk_qml
mkdir linux-build && cd linux-build
cmake ..
make
```

## Features

- **Real-time chat** via WebSocket with auto-reconnect, typing indicators, read receipts
- **Message actions:** reply, edit, delete, revoke (30 min window), forward, copy, save
- **File sharing:** images (multi-pick), video (up to 60s), arbitrary files, inline previews
- **Social timeline:** public + friends-only + per-user channels, like/comment, media posts
- **Friend system:** request/accept/reject workflow, online presence
- **Group chats:** create with member selection, join by invite code, roles (owner/admin/member), kick/leave/disband
- **Multi-device sessions:** up to 10 concurrent, kick from device management
- **Admin panel:** user management, ban/unban, role change, session overview
- **Search:** unified search across users, groups, posts, and messages
- **Dark/Light/System theme** with Sakura pink and Sky blue accents
- **Localization:** English and Chinese
- **Offline message cache** (Flutter: SQLite, QML: in-memory)
- **File deduplication** via SHA256, auto-cleanup on restart

## Tech Stack

| Component | Language | Key Libraries |
|-----------|----------|--------------|
| Backend | Go | `net/http`, `modernc.org/sqlite`, `gorilla/websocket`, `golang-jwt/jwt/v5` |
| Flutter | Dart | `provider`, `web_socket_channel`, `sqflite`, `file_picker`, `video_player`, `flutter_local_notifications` |
| QML | QML/C++ | `Qt6::Quick`, `Qt6::Network`, `Qt6::WebSockets` |

## API

The Go backend exposes a RESTful HTTP API and a WebSocket endpoint at `/ws`. See `momotalk_go/api.md` for complete documentation.

### Endpoints Summary

| Category | Endpoints |
|----------|-----------|
| Auth | `POST /api/auth/register`, `POST /api/auth/login`, `GET /api/auth/me`, `PATCH /api/auth/profile` |
| System | `GET /api/system/config`, `GET /api/system/capabilities` |
| Conversations | `GET /api/conversations`, `GET /api/conversations/:id`, `PATCH /api/conversations/:id`, `POST /api/conversations/read` |
| Messages | `POST /api/messages`, `GET /api/messages/:convId`, `POST /api/messages/:id/edit`, `POST /api/messages/:id/revoke`, `DELETE /api/messages/:id` |
| Groups | `POST /api/groups/create`, `POST /api/groups/join`, `POST /api/groups/leave`, `POST /api/groups/kick`, `DELETE /api/groups/:id`, `GET /api/groups/:id`, `GET /api/groups/:id/members`, `PATCH /api/groups/:id/name`, `PATCH /api/groups/:id/announcement`, `PATCH /api/groups/:id/role` |
| Friends | `POST /api/friends/request`, `POST /api/friends/accept`, `POST /api/friends/reject`, `GET /api/friends/requests`, `POST /api/friends/add`, `GET /api/friends/list` |
| Social | `POST /api/follow`, `DELETE /api/follow/:id`, `GET /api/following`, `POST /api/posts`, `GET /api/timeline`, `DELETE /api/posts/:id`, `POST /api/posts/:id/like`, `GET /api/posts/:id/comments`, `POST /api/posts/:id/comments`, `GET /api/users/:id/posts` |
| Search | `GET /api/search?type=USER\|GROUP\|POST\|MESSAGE&q=...` |
| Upload | `POST /api/upload` (multipart, max 32MB) |
| Sessions | `GET /api/sessions`, `DELETE /api/sessions/:id` |
| Admin | `GET /api/admin/stats`, `GET /api/admin/users`, `PUT /api/admin/users/:id/role`, `PUT /api/admin/users/:id/ban`, `PUT /api/admin/users/:id/unban`, `GET /api/admin/sessions`, `DELETE /api/admin/sessions/:id` |
| WebSocket | `/ws` — `{event, data}` protocol with ACK |

### Response Format

```json
{ "success": true, "data": ... }
{ "success": false, "error": { "code": "ERROR_CODE", "message": "..." } }
```

## Configuration

All config via environment variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `PORT` | `3000` | HTTP server port |
| `JWT_SECRET` | auto | JWT signing key (persisted to `.momotalk_secret`) |
| `CORS_ORIGIN` | echo | CORS allowed origin |
| `BCRYPT_COST` | `12` | bcrypt hash cost (4-20) |
| `ADMIN_USER` | — | Auto-create admin on first run |
| `ADMIN_PASSWORD` | — | Admin password (>=8 chars) |
| `TLS_CERT` | — | TLS cert path (enables HTTPS) |
| `TLS_KEY` | — | TLS key path |
