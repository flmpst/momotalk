# MoMoTalk 项目文档

## 项目概述

MoMoTalk 是一个基于 Qt Quick/QML 开发的跨平台即时通讯应用，支持桌面端（Linux/Windows/macOS）和移动端（Android）。

### 核心技术栈

- **框架**: Qt 6.7+ (Quick, Network, WebSockets)
- **语言**: C++17 (后端逻辑), QML (前端界面)
- **构建系统**: CMake 3.16+
- **通信协议**: HTTP REST API + WebSocket (实时消息)
- **部署平台**: Linux, Windows, macOS, Android (arm64-v8a)

### 架构特点

- **前后端分离**: QML 负责界面展示，C++ 负责应用初始化和平台集成
- **模块化设计**: 界面组件拆分为独立的 QML 文件
- **响应式布局**: 自动适配桌面端（分栏模式）和移动端（堆栈导航）
- **持久化存储**: 使用 Qt Settings 自动保存服务器地址和用户名
- **实时通讯**: WebSocket 实现消息推送，支持断线重连

## 项目结构

```
momotalk_qml/
├── main.cpp                    # C++ 入口文件
├── CMakeLists.txt              # CMake 构建配置
├── momotalk.pro                # Qt Creator 项目文件
├── build_apk.sh                # Android APK 构建脚本
├── Main.qml                    # 主窗口（包含全局状态和布局）
├── Login.qml                   # 登录界面
├── ContactList.qml             # 联系人列表
├── ChatInterface.qml           # 聊天界面
├── AppFunctions.qml            # 业务逻辑函数集合
├── CustomTitleBar.qml          # 自定义标题栏
├── android/                    # Android 配置目录
│   └── AndroidManifest.xml
├── MoMoTalk/                   # QML 模块输出目录
└── linux-build/                # Linux 构建输出
```

### 核心文件说明

| 文件 | 作用 |
|------|------|
| `main.cpp` | 应用入口，初始化 QGuiApplication 和 QML 引擎 |
| `Main.qml` | 主窗口，包含 WebSocket 连接、数据模型、响应式布局 |
| `Login.qml` | 登录界面，支持服务器地址配置和用户信息持久化 |
| `ContactList.qml` | 联系人列表组件，支持选择聊天对象和添加好友 |
| `ChatInterface.qml` | 聊天界面，显示消息列表和输入框 |
| `AppFunctions.qml` | 业务逻辑封装（登录、加载联系人、发送消息等） |
| `CustomTitleBar.qml` | 无边框窗口的自定义标题栏 |

## 构建和运行

### Linux 桌面端

```bash
# 1. 创建构建目录
mkdir linux-build && cd linux-build

# 2. 配置 CMake
cmake ..

# 3. 编译
make -j$(nproc)

# 4. 运行
./appMoMoTalk
```

### Android APK 构建

项目提供了 `build_apk.sh` 脚本用于构建 Android APK。

**前置要求**:
- Android SDK (已配置在 `$HOME/android-sdk`)
- Android NDK 26.1.10909125
- Qt 6.7.3 Android arm64-v8a
- JDK 17

**构建步骤**:
```bash
# 确保脚本有执行权限
chmod +x build_apk.sh

# 运行构建脚本
./build_apk.sh
```

构建完成后，APK 位于: `build-android/android-build/build/outputs/apk/debug/appMoMoTalk-debug.apk`

### 后端服务器要求

应用需要连接到后端服务器，支持以下 API 端点:

- `POST /api/login` - 用户登录/注册
- `GET /api/contacts/{userId}` - 获取联系人列表
- `POST /api/contacts/add` - 添加好友
- `GET /api/messages?userId={id}&targetId={id}` - 获取聊天历史

WebSocket 连接格式:
```json
{
  "type": "login",
  "userId": 123
}
```

消息推送格式:
```json
{
  "type": "new_message",
  "message": {
    "senderId": 123,
    "receiverId": 456,
    "content": "Hello",
    "createdAt": "2026-02-03T10:00:00Z"
  }
}
```

## 开发约定

### 代码风格

- **QML**: 使用 4 空格缩进，遵循 Qt Quick 最佳实践
- **C++**: 遵循 Qt 编码规范，使用 Qt 类型（如 QString, QUrl）
- **命名**: QML 属性使用 camelCase，信号使用 PascalCase

### 界面设计规范

- **主题色**: 沙勒粉 (`#ff96ab`) 作为主色调
- **背景色**: 白色 (`#ffffff`) 和浅灰蓝 (`#f1f7f8`)
- **字体**: 默认使用系统字体，标题加粗
- **响应式**: 宽度 < 600px 自动切换到移动端布局

### 开发注意事项

1. **跨平台输入法**: 不要在代码中硬编码 `QT_IM_MODULE`，由用户在系统层面配置
2. **WebSocket 状态**: 发送消息前检查 `socket.status === 1` (已连接状态)
3. **移动端返回键**: 手机模式下需要拦截物理返回键，避免意外退出应用
4. **持久化**: 使用 `Qt.labs.settings` 自动保存用户配置，无需手动处理文件 I/O

### 调试技巧

- 使用 `console.log()` 输出调试信息
- WebSocket 连接状态变化会输出日志（✅ 成功 / ❌ 错误）
- QML 模块加载失败会触发 `objectCreated` 回调并退出应用

## 已知问题和 TODO

- [ ] 添加消息发送失败重试机制
- [ ] 实现消息已读/未读状态
- [ ] 支持图片/文件发送
- [ ] 添加用户头像上传功能
- [x] 优化移动端键盘弹出时的界面适配
- [ ] 添加消息搜索功能