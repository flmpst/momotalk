# MoMoTalk

Monorepo: Go backend + Flutter client + QML client.

## Go Backend (`momotalk_go/`)

Single binary, HTTP API + WebSocket server. All `.go` files are `package main` flat layout.

**Build & run:**
```powershell
cd momotalk_go
rm -Force momotalk.db*; & "C:\Program Files\Go\bin\go.exe" build -o momotalk_server.exe .; ./momotalk_server
```

**Router:** `net/http` `ServeMux` (flat `HandleFunc`), NOT gorilla/mux.

**SQLite:** `modernc.org/sqlite` (pure Go, no cgo, CGO_ENABLED=0). Driver name `"sqlite"` (not `"sqlite3"`).

**Env vars:** `PORT`, `JWT_SECRET` (auto-generated → `.momotalk_secret`), `CORS_ORIGIN`, `BCRYPT_COST` (4-20), `ADMIN_USER`/`ADMIN_PASSWORD`, `TLS_CERT`/`TLS_KEY`.

**Key files:** `main.go` (entry, routes), `config.go` (globals), `ws.go` (WebSocket hub + auth), `session.go` (multi-device sessions), `chat.go` (messages), `group.go`, `admin.go`, `auth.go`, `upload.go`, `db.go` (migrations).

**WS protocol:** `{event, data}` with ACK mechanism. Device types: `pc`, `phone`, `pad`, `unknown`.

**Kick flow:** `gracefulKick` sends `disconnect` → removes from hub → closes conn. `kickSession` sends disconnect payload first, then closes conn.

**API format:** `{"success": true/false, "data": ..., "error": "..."}`.

## Flutter Client (`momotalk_flutter/`)

**Run:** `flutter run -d windows` or `flutter run -d <device-id>`.

**Platforms:** Windows (desktop) + Android (phone/pad). Android needs INTERNET permission + `usesCleartextTraffic=true` in `AndroidManifest.xml`.

**No custom title bar** — uses native Windows title bar.

**Device detection:** `dart:io` `Platform` class — `pc` on desktop, `phone`/`pad` via `MediaQuery` shortestSide >= 600.

**Key dependencies:** `provider` (state), `web_socket_channel`, `http`, `shared_preferences`, `sqflite`, `file_picker` (not `image_picker` for files).

**State:** Dual — `_MainWindowState` fields + `Provider.of<ChatState>(context)`.

**Timers/cleanup:** All `Timer` instances tracked in `_pendingTimers` list, cancelled in `dispose`. WS `StreamSubscription` saved to `_socketSubscription`.

## QML Client (`momotalk_qml/`)

Linux desktop only. Build: `mkdir linux-build; cd linux-build; cmake ..; make`.

Works on Linux with Qt6. Not tested on other platforms.

**Device detection:** `Qt.platform.os` — `pc` for desktop, `phone` for everything else.

**Upload:** C++ `fileuploader.h` (compiled at runtime). Uses queue pattern in `ChatInterface.qml` — single permanent signal handlers (`_onUploadSuccess`/`_onUploadFailed`), `doSend()` only enqueues.

**Known issues:** Do not use on mobile (Qt mobile support problematic).

## General

- Go is the single source of truth for API. Clients only consume.
- Network proxy needed for Go module downloads on this machine.
- Binary triggers Huorong false positive (not malware).
- `.momotalk_secret` is gitignored (auto-generated JWT secret persisted by server).

## Pre-push checks

**Always run before pushing any change:**
- Flutter: `flutter analyze` — no errors allowed (info/warning ok)
- Go: `go build -o momotalk_server.exe .` — must compile cleanly
- Verify both commands pass before `git push`
