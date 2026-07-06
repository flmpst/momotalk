# MoMoTalk 项目交接文档

## 项目概述
蔚蓝档案 Momotalk 风格的即时通讯应用，含 Timeline 社交功能。

## 三个仓库位置

| 仓库 | 路径 | 说明 |
|------|------|------|
| Go 后端 | `/mnt/extra/momotalk_go/` | 主力后端，单二进制部署 |
| Flutter 客户端 | `/mnt/extra/momotalk_flutter/` | 跨平台客户端（手机+桌面） |
| QML 客户端 | `/mnt/extra/momotalk_qml/` | KDE/lxqt 桌面专用 |
| Monorepo | `/mnt/extra/momotalk_project/` | 整合仓库（含 docs） |
| 旧版 TS 后端 | `/mnt/extra/momotalk/` | 仅供参考 |

## 当前状态

### ✅ 已完成
- 注册/登录/自动登录
- 好友系统 + 好友请求确认
- 私聊/群组（创建/加入/退出/踢人/解散/公告）
- WebSocket 实时推送 + 离线消息同步
- 文件/图片/视频上传（multipart + JSON path）
- Timeline 社交功能（发帖/点赞/评论/时间线）
- 关注系统
- 消息撤回（30分钟内）
- 深色模式（跟随系统，主色 #60ade6）
- Flutter 移动端兼容性修复
- QML 文案统一（去游戏术语）
- API 文档完整（30+ 端点）

### 🔧 已完成（API 重构）
1. **conversationId 模型** — 替代 type+targetId ✅
2. **conversations 去重** — `{id, type, peer, lastMessage, unreadCount, muted, pinned, archived}` ✅
3. **Timeline channel** — PUBLIC/FRIENDS/USER:xxx/GROUP:xxx ✅
4. **资源命名统一** — /users, /groups, /conversations, /messages, /posts, /comments, /uploads ✅
5. **WebSocket** — `{event, data}` 统一格式 + ACK 机制 ✅
6. **上传返回元数据** — mime, size, sha256 ✅
7. **群组角色** — OWNER/ADMIN/MEMBER ✅
8. **评论回复** — replyToCommentId ✅
9. **消息编辑/删除** — 区分撤回和删除（deletedAt 软删除） ✅
10. **搜索接口** — GET /search/users, /search/messages, /search/posts, /search/groups ✅
11. **统一错误格式** — `{success, data, error: {code, message}}` ✅
12. **消息类型** — TEXT, IMAGE, VIDEO, FILE, VOICE, SYSTEM ✅
13. **Presence** — lastSeen 在线状态 ✅
14. **会话设置** — muted, pinned, archived ✅
15. **帖子编辑时间** — editedAt ✅

### 🚫 已知问题
- QML: PostEditor 文件上传需 `QML_XHR_ALLOW_FILE_READ=1` 环境变量（已改用 C++ FileUploader 解决）
- Flutter: 深色模式已修复，但部分 widget 还有硬编码色

## 技术栈
- **后端**: Go 1.26 + SQLite + gorilla/websocket + golang-jwt + bcrypt
- **Flutter**: Flutter 3.38 + Dart 3.10 + Provider + SQLite + WebSocket
- **QML**: Qt 6.7 + C++17 + CMake + WebSocket
- **QML C++**: fileuploader.h（QNetworkAccessManager + QHttpMultiPart）

## 关键文件

### Go 后端
- `/mnt/extra/momotalk_go/main.go` — 全部后端逻辑（~2000行）
- `/mnt/extra/momotalk_go/fileuploader.h` — C++ 文件上传器

### Flutter
- `/mnt/extra/momotalk_flutter/lib/main.dart` — 主入口 + 状态管理
- `/mnt/extra/momotalk_flutter/lib/theme/app_colors.dart` — 主题系统
- `/mnt/extra/momotalk_flutter/lib/pages/` — 各页面
- `/mnt/extra/momotalk_flutter/lib/widgets/` — 各组件
- `/mnt/extra/momotalk_flutter/lib/services/` — API 服务
- `/mnt/extra/momotalk_flutter/lib/models/` — 数据模型

### QML
- `/mnt/extra/momotalk_qml/Main.qml` — 主入口 + 全局状态
- `/mnt/extra/momotalk_qml/*.qml` — 所有 QML 组件
- `/mnt/extra/momotalk_qml/main.cpp` — C++ 入口
- `/mnt/extra/momotalk_qml/fileuploader.h` — C++ 文件上传器
- `/mnt/extra/momotalk_qml/CMakeLists.txt` — 构建配置

## 构建命令

### Go 后端
```bash
cd /mnt/extra/momotalk_go
rm -f momotalk.db* && go build -o momotalk_server .
./momotalk_server
```

### Flutter
```bash
cd /mnt/extra/momotalk_flutter
flutter pub get && flutter build linux --debug
```

### QML
```bash
cd /mnt/extra/momotalk_qml/linux-build
rm -rf * && CXX=/usr/bin/g++ cmake .. && CXX=/usr/bin/g++ make -j$(nproc)
./appMoMoTalk
```

## API 测试
```bash
cd /mnt/extra/momotalk_go
python3 test_client  # 或
./test_client
```

## 压力测试
```bash
cd /mnt/extra/momotalk_go
python3 stress_test.py
```

## 用户偏好
- 语言：中文
- 后端：Go（不要 npm/Node.js）
- Flutter 跨平台，QML 仅 KDE/lxqt
- 深色模式跟随系统，主色 #60ade6
- Timeline 用 Markdown 存储文本
- FruLink 风格（蔚蓝档案第二部社交媒体）
- API 要整洁，资源命名统一
