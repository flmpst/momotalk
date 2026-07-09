# MoMoTalk

Monorepo: Go backend + Flutter client + QML client (legacy).

## Go Backend (`momotalk_go/`)

Single binary, HTTP API + WebSocket server. All `.go` files are `package main` flat layout.

**Build & run:**
```powershell
cd momotalk_go
rm -Force momotalk.db*; & "C:\Program Files\Go\bin\go.exe" build -o momotalk_server.exe .; ./momotalk_server
```

**Router:** `net/http` `ServeMux` (flat `HandleFunc`), NOT gorilla/mux.
- `mux.HandleFunc("/api/auth/register", cors + bodyLimit + logRequest + rateLimit + handleRegister)`
- `mux.HandleFunc("/api/auth/login", cors + bodyLimit + logRequest + rateLimit + handleLogin)`
- `mux.HandleFunc("/api/auth/me", authAPI + handleGetMe)`
- `mux.HandleFunc("/api/auth/profile", authAPI + handleUpdateProfile)`
- `mux.HandleFunc("/api/system/config", handleSystemConfig)` — no auth
- `mux.HandleFunc("/api/system/capabilities", handleSystemCapabilities)` — no auth
- `mux.HandleFunc("/api/conversations", authAPI + handleGetConversations)`
- `mux.HandleFunc("/api/conversations/", authAPI + handleGetConversation / handleUpdateConversation)`
- `mux.HandleFunc("/api/messages", authAPI + handleSendMessage)`
- `mux.HandleFunc("/api/messages/", authAPI + handleGetMessages / handleEditMessage / handleRevokeMessage / handleDeleteMessage)`
- `mux.HandleFunc("/api/users/", authAPI + handleGetUser / handleGetUserPosts)`
- `mux.HandleFunc("/api/friends/...", authAPI + ...)`
- `mux.HandleFunc("/api/follow", authAPI + handleFollow)`
- `mux.HandleFunc("/api/follow/", authAPI + handleUnfollow)`
- `mux.HandleFunc("/api/following", authAPI + handleGetFollowing)`
- `mux.HandleFunc("/api/groups/...", authAPI + ...)`
- `mux.HandleFunc("/api/upload", cors + logRequest + authenticate + handleUpload)`
- `mux.HandleFunc("/api/posts", authAPI + handleCreatePost)`
- `mux.HandleFunc("/api/posts/", authAPI + handleDeletePost / handleLikePost / handlePostComments)`
- `mux.HandleFunc("/api/timeline", authAPI + handleGetTimeline)`
- `mux.HandleFunc("/api/search", authAPI + handleSearch)`
- `mux.HandleFunc("/api/sessions", cors + logRequest + authenticate + handleSessionsList)`
- `mux.HandleFunc("/api/sessions/", cors + logRequest + authenticate + handleSessionsKick)`
- `mux.HandleFunc("/api/admin/...", cors + logRequest + adminOnly + ...)`
- `mux.HandleFunc("/uploads/", corsHandler + http.FileServer)`
- `mux.HandleFunc("/ws", handleWebSocket)`
- `mux.HandleFunc("/", handleWebSocket OR http.NotFound)`

**SQLite:** `modernc.org/sqlite` (pure Go, no cgo, CGO_ENABLED=0). Driver name `"sqlite"` (not `"sqlite3"`).

**Key files:** `main.go` (entry, routes), `config.go` (globals), `ws.go` (WebSocket hub + auth), `session.go` (session management), `chat.go` (messages), `group.go`, `social.go`, `admin.go`, `auth.go`, `upload.go`, `db.go` (migrations), `middleware.go` (CORS, auth, logging, rate limit), `utils.go` (helpers, ID gen, conversation utils), `models.go` (type defs), `search.go` (unified search), `timeline.go` (posts/social feed).

**WS protocol:** `{"event": <string>, "data": <object>}` with ACK mechanism. Events: `auth`, `message`, `typing`, `read`. Receives: `new_message`, `message_ack`, `message_revoked`, `message_deleted`, `message_edited`, `typing`, `friend_request`, `friend_accepted`, `group_destroyed`, `group_name_updated`, `group_announcement_updated`, `new_comment`, `new_like`, `user_status`, `conversation_updated`, `read_receipt`, `disconnect`, `error`.

**Kick flow:** `Disconnect()` sends `disconnect` → removes from hub → closes conn.

**API format:** `{"success": true/false, "data": ..., "error": {"code": "...", "message": "..."}}`.

**`created_at` gotcha:** `DEFAULT CURRENT_TIMESTAMP` produces `YYYY-MM-DD HH:MM:SS`. Code that needs to compare/parse must either (a) write `created_at` explicitly in RFC3339 (`time.Now().UTC().Format(time.RFC3339)`) in the INSERT, or (b) try both parse formats (`time.RFC3339` + `"2006-01-02 15:04:05"`) as fallback. Existing code does (a) — always include `created_at` in INSERT to keep format consistent.

**Auth middleware chain:** `cors` → `bodyLimit` → `logRequest` → `rateLimit` (auth endpoints only) → `authenticate` → `adminOnly` (admin endpoints only).

**Response format helper:** All handlers use `jsonResponse(w, status, data)` for success, `jsonError(w, status, code, message)` for errors.

**DB tables:** `users`, `contacts`, `friend_requests`, `follows`, `conversations`, `messages`, `groups_table`, `group_members`, `posts`, `post_likes`, `post_comments`, `offline_messages`, `file_hashes`.

**Config (env vars):** `PORT` (3000), `JWT_SECRET` (auto → `.momotalk_secret`), `CORS_ORIGIN` (echo by default), `BCRYPT_COST` (4-20, default 12), `ADMIN_USER`/`ADMIN_PASSWORD` (auto-create on first run), `TLS_CERT`/`TLS_KEY`.

**Upload:** MIME detection via `http.DetectContentType()` fallback when client sends `application/octet-stream`. File dedup via SHA256 hash table `file_hashes`. Auto-cleanup on restart (files without hash entry).

## Flutter Client (`momotalk_flutter/`)

**Run:** `flutter run -d windows` or `flutter run -d <device-id>` or `flutter run -d chrome`.

**Platforms:** Windows (desktop), Android (phone/pad), Web (Chrome).

**Architecture:** Monolithic `StatefulWidget` (`_MainWindowState` in `main.dart`) holds all runtime state. Pages receive data + callbacks via constructor parameters. Provider (`ChatState` ChangeNotifier) used for cross-cutting state (theme, user identity, message persistence).

**Pages:**
- `ServerSelectPage` — enter server URL, saved to SharedPreferences
- `LoginPage` — username/password login
- `RegisterPage` — username/password registration
- `ChatPage` — message bubbles + input bar (reply, edit, delete, revoke, forward, file upload, image preview, @mentions, typing indicator, search, scroll-to-bottom, load-more)
- `TimelinePage` — social feed with channels, like/comment, post creation
- `ProfileEditPage` — avatar upload, name/bio/password, friend code display

**Services:**
- `TimelineService` — all timeline/social API calls
- `NotificationService` — `flutter_local_notifications` wrapper, platform-specific init
- `MessageDatabaseService` — local SQLite cache via `sqflite`
- `FileCache` — temp dir disk cache with FNV-1a hash keys

**State:** `_MainWindowState` fields + `Provider.of<ChatState>(context)`. `ValueNotifier` instances for fine-grained refresh: `_messageRefreshNotifier`, `_timelineRefreshNotifier`, `_commentRefreshNotifier`.

**Timers/cleanup:** All `Timer` instances tracked in `_pendingTimers` list, cancelled in `dispose`. WS `StreamSubscription` saved to `_socketSubscription`.

**WebSocket:** Connected with token auth, auto-reconnect with exponential backoff. Message ACK tracking (`_pendingAcks`) with HTTP fallback after 5s timeout, retry up to 3 times.

**Platform-specific code (conditional exports):**
- `utils/download.dart` → `download_web.dart` (dart:html Blob) / `download_stub.dart` (save to ~/Downloads)
- `utils/context_menu.dart` → `context_menu_web.dart` (disable browser right-click) / `context_menu_stub.dart` (no-op)
- `kIsWeb` guards for `Image.file`/`Image.network`, `MultipartFile.fromPath`/`fromBytes`, avatar upload

**Key dependencies:** `provider`, `web_socket_channel`, `http`, `shared_preferences`, `sqflite`, `file_picker`, `image_picker`, `video_player`, `flutter_local_notifications`, `system_tray`, `cupertino_icons`.

**Localization:** English + Chinese via custom `AppLocalizations` delegate + `flutter_localizations`.

**Theme:** Light (Sakura pink #FF96AB) / Dark (Blue #60ADE6) / System-follow. ThemeMode cycling via sidebar or contact header.

**Desktop layout:** `Row` with `SideBar` (200px) + `Expanded` + `Offstage` pages. Mobile: `IndexedStack` + `BottomNavigationBar`.

**Device detection:** `dart:io` `Platform` — `pc` on desktop; `phone`/`pad` via `MediaQuery` shortestSide >= 600.

## QML Client (`momotalk_qml/`)

Legacy Linux desktop client. Build: `mkdir linux-build; cd linux-build; cmake ..; make`. Works with Qt6 (Quick, Network, WebSockets). Not tested on other platforms.

**Architecture:** Single `Main.qml` orchestrator + `AppFunctions.qml` business logic layer. C++ side is thin: `main.cpp` + `fileuploader.h` (header-only FileUploader/FileDownloader).

**Features:** Chat, timeline, groups, friends, file uploads, session management, admin panel.

**Device detection:** `Qt.platform.os` — `pc` for desktop, `phone` for everything else.

**Known issues:** Qt mobile support problematic, not recommended for mobile use.

## General

- Go is the single source of truth for API. Clients only consume.
- Network proxy needed for Go module downloads on this machine.
- Binary triggers Huorong false positive (not malware).
- `.momotalk_secret` is gitignored (auto-generated JWT secret persisted by server).

## Pre-push checks

**Always run before pushing any change:**
- Flutter: use `dart-mcp-server_analyze_files` tool (preferred) or `flutter analyze` — no errors allowed (info/warning ok)
- Go: `go build -o momotalk_server.exe .` — must compile cleanly
- Verify both pass before `git push`

**Available dart-mcp-server tools (prefer over shell commands):**
- `analyze_files` — lint check (instead of `flutter analyze`)
- `dart_fix` — apply lint fixes (instead of `dart fix --apply`)
- `run_tests` — run tests (instead of `flutter test`)
- `pub` — package management (instead of `flutter pub get/add`)
- `pub_dev_search` — search packages on pub.dev
- `resolve_workspace_symbol` — fuzzy symbol lookup
- `list_devices` — list Flutter devices
- `hover` — get type/docs at cursor position
- `signature_help` — get function signature info
