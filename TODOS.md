# MoMoTalk — TODOS

## Go Backend (`momotalk_go/`)

### 🔴 崩溃/安全级

- [ ] 非 auth 端点无 rate limit（目前 `authLimiter` 只绑在 register/login）
- [ ] token 无刷新机制，过期只能重新登录
- [ ] 上传 MIME 检测可能被绕过（`http.DetectContentType` 仅 fallback，可伪造）
- [ ] `isBanned()` 每次查 DB 无缓存
- [ ] 所有 handler 直接操作 `db` 全局变量，无可测试性

### 🟡 质量级

- [ ] 无任何测试覆盖（API handler、DB migration 裸奔）
- [ ] 全量 `log.Printf`，无结构化日志（等级、字段、trace ID）
- [ ] `authAPI` middleware chain 在每个路由重复拼装，可提取工厂函数
- [ ] `handleGetUserPosts` / `handleGetTimeline` 的隐私检查逻辑重复，可提取 `canViewUserPosts()`
- [ ] `file_hashes` 表自动清理只发生在重启时，缺少定期 GC
- [ ] 部分 handler 中 `json.NewDecoder(r.Body)` 后未 `r.Body.Close()`
- [ ] HTTP server 缺少 `MaxHeaderBytes` 限制
- [ ] 无请求 ID / 链路追踪，日志难以关联

---

## Flutter Client (`momotalk_flutter/`)

### 🔴 崩溃/功能级

- [ ] `kIsWeb` 与 `dart:io` Platform 混用导致部分页面 web 下直接抛异常
- [ ] `MessageDatabaseService.findMessageById()` 查询本地 `id` 列（auto increment），但调用方传的是 server msgId（UUID），永远查不到
- [ ] 文件/图片选择器在 web 端部分情况崩溃（`MultipartFile.fromPath` 不支持 web）
- [ ] `_MainWindowState` 与 `ChatState` 部分状态重复（`myUserId`, `myUserName` 等），双向同步可能不一致

### 🟡 质量级

- [ ] 88 个 info-level lint warning（`avoid_print` 57 个，`use_build_context_synchronously` 31 个）
- [ ] `_MainWindowState` ~2300 行，承载全部业务逻辑（消息、好友、群组、帖子、管理面板），应拆分
- [ ] 部分 `setState` 在 async gap 后仍无 `mounted` 检查
- [ ] HTTP 超时刚加（15s），但 `TimelineService` / `FileCache` / `ChatPage._apiRequest` 仍用裸 `http.get`
- [ ] `sqflite` 本地缓存已建表但几乎不用（消息不落盘，离线消息不走本地）
- [ ] `pendingAcks` 无超时清理，异常情况可能泄露
- [ ] WS 重连指数退避上限 30s，但 `reconnectAttempt` 永不重置（除非连上）
- [ ] `_FriendRequestCount` 只在打开 dialog 时更新，无 badge 推送
- [ ] `video_player` 在 web 端不支持，降级逻辑不完整

### 🔵 代码清理

- [ ] `Mu` variant finder 相关代码（`mu_lookup`, `variant_finder` 等）未使用
- [ ] `download.dart` / `download_web.dart` / `download_stub.dart` 中 `download_stub` 从未被 import
- [ ] `context_menu_web.dart` / `context_menu_stub.dart` 同理

---

## QML Client (`momotalk_qml/`)

### 🔴 崩溃级

- [ ] `AppFunctions.qml:28` — `createXHR()` 调用自身，无限递归栈溢出（所有 `func.createXHR()` 都炸）
- [ ] `AppFunctions.qml:420` — `acceptFriendRequest()` 发到 `/api/messages` 而非 `/api/friends/accept`

### 🟠 功能错误级

- [ ] `AppFunctions.qml:368` — `loadConversations()` 几乎不被调用，联系人列表只走 `/api/friends/list` 看不到群聊
- [ ] `ChatInterface.qml:303` — 文件上传用 JSON 体而非 `multipart/form-data`，后端不认
- [ ] `PostEditor.qml:156` — channel 传小写 `"public"`，后端期望大写 `"PUBLIC"`
- [ ] `ChatInterface.qml:658` — 回复菜单 `senderName` 拿到群名而非实际发消息的人
- [ ] `Main.qml:445` — 群聊 typing indicator 永远不显示（拿用户 ID 比群 ID）

### 🟡 质量级

- [ ] 大部分 XHR 无错误处理（只检查 `status === 200`），超时无 `ontimeout`
- [ ] XHR 回调在 Dialog 销毁后仍可能执行，访问已销毁对象
- [ ] `MyProfile.qml:296` — 复制好友码只打了 `console.log`，未调剪贴板 API
- [ ] `Main.qml:384,405` — 重复 `var senderName` 声明，Qt6 strict mode 警告
- [ ] `CreateGroup.qml:203` — 脆弱的 DOM 遍历选取成员（`children[0].children[0].children[i]...`）
- [ ] `CMakeLists.txt:9` — 缺 `Qt6::Multimedia` `Qt6::QuickDialogs2` 依赖
- [ ] `Main.qml:1206` — `onCreateGroup` 的 `friendList` 只在 `Component.onCompleted` 填充一次，不随联系人变更刷新
- [ ] `GroupManage.qml:499` — `saveAnnouncement()` 先改 UI 再调 API，失败后 UI 假象
- [ ] 每次 WS `new_message` 都调 `func.loadContacts()`（HTTP 全表刷新），高频消息下浪费严重
- [ ] `loadHistoryInternal()` 每次清空重建 `messageModel`，消息列表 flicker
- [ ] `search()` 串行发 3 个 XHR，应并行
- [ ] `TimelinePage` 的 like/delete/comment 操作都触发 `loadPosts()` 全量重载

### 🔵 代码清理

- [ ] `EmptyState.qml` — 未被引用，死代码
- [ ] ~~`FrulinkHeader.qml` — 品牌名不一致~~（FruLink 是帖子功能名，正常）
- [ ] `ChatInterface.qml:24,50` — `forwardMessage` signal 声明/发送但从未被连接
- [ ] `Login.qml:1-4` — 混用 `QtQuick 2.15` 显式版本 vs 其他文件 versionless 导入
- [ ] `Makefile` — 含本机绝对路径，应 `.gitignore`
- [ ] `momotalk.pro` — Qt Creator 生成文件，不应入仓

---

## 跨平台

- [ ] 无 CI/CD（lint + build + test）
- [ ] 无集成测试（API mock → client）
- [ ] Go 是 single source of truth，但 API 文档分散在 `AGENTS.md` + `momotalk_go/api.md` 两份，可能不一致
