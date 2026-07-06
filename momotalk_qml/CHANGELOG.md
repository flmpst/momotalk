# MoMoTalk QML Changelog

## v2.0.0 (2026-07-02)

### 定位
仅支持 KDE/lxqt 桌面 Linux，不支持移动端。

### 新增功能
- **好友请求确认系统**：发送/接受/拒绝好友请求，WebSocket 推送
- **消息撤回**：消息可撤回（30分钟内）
- **Typing 指示器**：输入状态显示
- **在线状态**：联系人列表在线绿点
- **文件/图片上传**：聊天中可发送图片
- **Timeline 社交功能**：发帖（Markdown）、点赞、评论
- **消息分页**：上拉加载更多历史

### Bug 修复
- **群聊全部失效**：`loadHistory`/`sendMessage`/`markAsRead` 硬编码 `type=PRIVATE` 改为 `window.currentChatType`
- **API 端点更新**：匹配 Go 后端 v7 API（`/api/auth/login`、`/api/conversations`、`/api/history` 等）
- **WebSocket 认证格式**：从 `type:"login"` 改为 `type:"auth"` + token
- **会话列表模型**：字段名从 `content` 改为 `lastMsgContent`，添加 `type`/`unreadCount`

### 桌面兼容性
- 响应式布局：`width < 600` 切换移动端堆栈模式
- 桌面模式：左侧联系人列表(300px) + 右侧聊天(fill)
- 窗口可自由缩放，最小支持 800x600
- 无边框窗口 + 自定义标题栏

### 支持的环境
- **KDE Plasma** 5.x / 6.x
- **LXQt** 1.x
- **GNOME** (X11/Wayland)
- **Qt 6.7+**
- **分辨率**：1280x720 ~ 3840x2160

### 技术栈
- Qt 6.7 (Quick, Network, WebSockets)
- C++17 + QML
- CMake 3.16+
- SQLite 本地设置存储
