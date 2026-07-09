import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtWebSockets
import QtCore
import Qt.labs.platform

/// MoMoTalk QML 主窗口
/// 蔚蓝档案 Momotalk 风格的即时通讯应用（KDE/lxqt 桌面版）
/// 
/// 架构：
/// - 无边框窗口 + 自定义标题栏
/// - 响应式布局（宽度 < 600 切换移动端堆栈模式）
/// - WebSocket 实时消息推送
/// - SQLite 本地设置存储
/// 
/// 主要组件：
/// - 左侧：联系人列表（桌面模式固定 300px）
/// - 右侧：聊天页面（填充剩余空间）
/// - 底部：输入栏 + 发送按钮
/// 
/// 主题系统：
/// - 跟随系统深色/浅色模式
/// - 主色：深色 #60ade6，浅色 #ff96ab
/// - 支持自定义调色板
Window {
    id: window
    width: 1000
    height: 700
    visible: true
    color: darkMode ? "#0a0a0a" : "#ffffff"
    title: "MoMoTalk"

    // 关闭时最小化到托盘
    onClosing: function(close) {
        close.accepted = false
        window.hide()
    }

    // --- 无边框与窗口标志 ---
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowSystemMenuHint

    // --- 窗口状态跟踪 ---
    property bool _windowActive: true

    onActiveChanged: _windowActive = window.active

    // --- 托盘图标 ---
    SystemTrayIcon {
        visible: true
        icon.source: Qt.resolvedUrl("icon.png")
        tooltip: "MoMoTalk"

        onActivated: {
            window.showNormal()
            window.raise()
            window.requestActivate()
        }

        menu: Menu {
            MenuItem {
                text: "显示窗口"
                onTriggered: {
                    window.showNormal()
                    window.raise()
                    window.requestActivate()
                }
            }
            MenuItem {
                text: "退出"
                onTriggered: Qt.quit()
            }
        }
    }

    // --- 桌面通知 ---
    Notification {
        id: desktopNotification
    }

    function createXHR() {
        var xhr = new XMLHttpRequest();
        xhr.timeout = 15000;
        return xhr;
    }

    function _previewContent(text) {
        var clean = text.replace(/[\r\n]+/g, " ");
        return clean.length > 80 ? clean.substring(0, 80) + "…" : clean;
    }

    // --- 深色模式：跟随系统，可通过 Settings 覆盖 ---
    property bool darkMode: Qt.styleHints.colorScheme === Qt.Dark
    property bool forceLightMode: false

    Connections {
        target: Qt.styleHints
        function onColorSchemeChanged() {
            if (!forceLightMode)
                window.darkMode = Qt.styleHints.colorScheme === Qt.Dark
        }
    }

    // 切换主题：System → Light → Dark → System
    property int _themeMode: 0 // 0=System, 1=Light, 2=Dark
    function toggleTheme() {
        _themeMode = (_themeMode + 1) % 3
        if (_themeMode === 0) {
            forceLightMode = false
            darkMode = Qt.styleHints.colorScheme === Qt.Dark
        } else if (_themeMode === 1) {
            forceLightMode = true
            darkMode = false
        } else {
            forceLightMode = true
            darkMode = true
        }
    }

    // --- 主题色 ---
    readonly property color primaryLight: "#ffb1c1"
    readonly property color primaryDark: "#e08599"
    readonly property color accent: "#ff96ab"
    readonly property color darkPrimary: "#60ade6"
    readonly property color darkPrimaryLight: "#7ec0f0"
    readonly property color darkPrimaryDark: "#4a90c0"
    readonly property color primaryColor: darkMode ? darkPrimary : "#ff96ab"
    readonly property color primaryLightColor: darkMode ? darkPrimaryLight : primaryLight
    readonly property color primaryDarkColor: darkMode ? darkPrimaryDark : primaryDark
    readonly property color errorColor: "#ff4d4f"

    // 亮色
    readonly property color lightBg: "#f1f7f8"
    readonly property color lightSurface: "#ffffff"
    readonly property color lightSurfaceVariant: "#f5f5f5"
    readonly property color lightText: "#333333"
    readonly property color lightTextSecondary: "#666666"
    readonly property color lightSubtitle: "#999999"
    readonly property color lightDivider: "#e0e0e0"
    readonly property color lightBorder: "#dddddd"
    readonly property color lightBubbleMe: "#3f93d1"
    readonly property color lightBubbleOther: "#ffffff"
    readonly property color lightSidebar: "#44596b"
    readonly property color lightSidebarHeader: "#5f7387"

    // 暗色
    readonly property color darkBg: "#0a0a0a"
    readonly property color darkSurface: "#1a1a1a"
    readonly property color darkSurfaceVariant: "#252525"
    readonly property color darkText: "#e8e8e8"
    readonly property color darkTextSecondary: "#b0b0b0"
    readonly property color darkSubtitle: "#777777"
    readonly property color darkDivider: "#2a2a2a"
    readonly property color darkBorder: "#333333"
    readonly property color darkBubbleMe: "#1a6db5"
    readonly property color darkBubbleOther: "#252525"
    readonly property color darkSidebar: "#0f0f0f"
    readonly property color darkSidebarHeader: "#151515"

    // 当前主题色
    readonly property color bgColor: darkMode ? darkBg : lightBg
    readonly property color surfaceColor: darkMode ? darkSurface : lightSurface
    readonly property color surfaceVariantColor: darkMode ? darkSurfaceVariant : lightSurfaceVariant
    readonly property color textColor: darkMode ? darkText : lightText
    readonly property color textSecondaryColor: darkMode ? darkTextSecondary : lightTextSecondary
    readonly property color subtitleColor: darkMode ? darkSubtitle : lightSubtitle
    readonly property color dividerColor: darkMode ? darkDivider : lightDivider
    readonly property color borderColor: darkMode ? darkBorder : lightBorder
    readonly property color bubbleMeColor: darkMode ? darkBubbleMe : lightBubbleMe
    readonly property color bubbleOtherColor: darkMode ? darkBubbleOther : lightBubbleOther
    readonly property color sidebarColor: darkMode ? darkSidebar : lightSidebar
    readonly property color sidebarHeaderColor: darkMode ? darkSidebarHeader : lightSidebarHeader

    // --- 全局调色板 ---

    // --- 全局状态变量 ---
    property string serverUrl: "http://127.0.0.1:3000"
    property string socketUrl: "ws://127.0.0.1:3000/ws"
    property string myUserId: "" // UUID 是字符串类型
    property string myUserName: ""
    property string myFriendCode: ""
    property string myToken: "" // 新增：JWT token
    property string myAvatar: "" // 新增：头像
    property string myBio: "" // 新增：个人简介
    property string myRole: "user"
    property string currentChatId: ""
    property string currentChatName: ""
    property string currentChatType: "PRIVATE" // 新增：聊天类型 PRIVATE/GROUP
    property string typingUserName: "" // 正在输入的用户
    property bool _isLoadingHistory: false
    property bool _hasMoreHistory: true

    // 响应式判断：宽度小于 600px 视为手机模式
    property bool isMobile: width < 600

    // --- 数据模型 ---
    // 联系人列表模型（好友 + 群组）
    ListModel { id: contactModel }
    // 消息列表模型（当前聊天的消息）
    ListModel { id: messageModel }

    // --- 自动登录检查 ---
    // 应用启动时检查本地 token，尝试自动登录
    Component.onCompleted: {
        console.log("🚀 应用启动，检查自动登录...");
        if (window.myToken && window.myToken !== "") {
            checkAutoLogin();
        } else {
            console.log("📝 未找到 token，显示登录页");
        }
    }

    function checkAutoLogin() {
        console.log("🔍 检查 token 有效性...");
        var xhr = func.createXHR();
        xhr.open("GET", window.serverUrl + "/api/auth/me");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var resp = JSON.parse(xhr.responseText);
                        // 后端返回 {success: true, data: {id, name, ...}}
                        var user = resp.success ? resp.data : resp;
                        console.log("✅ 自动登录成功:", user.name);
                        user.token = window.myToken;
                        user.role = user.role || "user";
                        handleLoginDone(user, window.serverUrl);
                    } catch(e) {
                        console.error("❌ 自动登录解析响应失败:", e);
                        window.myToken = "";
                    }
                } else {
                    console.log("❌ Token 无效或过期，清除并显示登录页");
                    window.myToken = "";
                }
            }
        };
        xhr.send();
    }

    // Main.qml
    function handleLoginDone(user, url) {
        console.log("🚀 执行 handleLoginDone，正在同步接入点...");

        // 1. 存用户信息
        window.myUserId = user["id"] || "";
        window.myUserName = user["name"] || "";
        window.myFriendCode = user["friendCode"] || "";
        window.myToken = user["token"] || "";
        window.myRole = user["role"] || "user";

        // 2. 协议转换：把 http://127.0.0.1:3000 变成 ws://127.0.0.1:3000
        let targetWsUrl = url.replace(/^http:/i, "ws:").replace(/^https:/i, "wss:") + "/ws";
        window.socketUrl = targetWsUrl;

        console.log("📡 目标 WebSocket 地址:", window.socketUrl);

        // 3. 初始化本地数据库
        if (func) func.initDatabase();

        // 4. 激活 Socket
        if (socket) {
            socket.url = window.socketUrl;
            if (!socket.active) socket.active = true;
            console.log("🔌 WebSocket 链路启动指令已发出");
        } else {
            console.error("❌ 找不到 id 为 socket 的组件！");
        }

        // 5. 加载 UI 和数据
        if (func) func.loadContacts();
        timelinePage.loadFollowing();
        authLoader.source = ""; // 卸载登录/服务器选择层
    }

    // Main.qml
    function handleLogout() {
        console.log("🚪 执行登出...");

        // 1. 清除用户信息
        window.myUserId = "";
        window.myUserName = "";
        window.myFriendCode = "";
        window.myToken = "";
        window.myRole = "user";

        // 2. 清除当前聊天状态
        window.currentChatId = "";
        window.currentChatName = "";
        window.currentChatType = "PRIVATE";

        // 3. 停止重连
        reconnectTimer.stop();
        socket.reconnectAttempt = 0;

        // 4. 关闭 WebSocket
        if (socket) {
            socket.active = false;
        }

        // 4. 清空数据模型
        contactModel.clear();
        messageModel.clear();

        // 5. 显示登录页
        authLoader.source = "Login.qml";
        console.log("✅ 登出完成，返回登录页");
    }

    // --- 逻辑处理组件 ---
    AppFunctions {
        id: func
        window: window
        contactModel: contactModel
        messageModel: messageModel
        socketApi: socket
    }

    WebSocket {
        id: socket
        url: window.socketUrl
        active: false

        property int reconnectAttempt: 0

        onStatusChanged: (status) => {
            if (status === WebSocket.Open) {
                console.log("✅ [Socket] 已连接: " + url);
                socket.reconnectAttempt = 0;
                sendTextMessage(JSON.stringify({
                    "event": "auth",
                    "data": {"token": window.myToken, "device": Qt.platform.os === "windows" || Qt.platform.os === "osx" || Qt.platform.os === "linux" ? "pc" : "phone"}
                }));
            } else if (status === WebSocket.Error) {
                console.error("❌ [Socket] 错误: " + errorString);
            } else if (status === WebSocket.Closed) {
                console.log("🔌 [Socket] 连接已关闭");
                if (window.myToken && window.myToken !== "") {
                    socket.reconnectAttempt++;
                    var delay = Math.min(socket.reconnectAttempt, 5) * 2000;
                    console.log("🔄 [Socket] " + delay/1000 + "秒后重连 (第" + socket.reconnectAttempt + "次)...");
                    reconnectTimer.interval = delay;
                    reconnectTimer.start();
                }
            }
        }

        onTextMessageReceived: (msg) => {
            try {
                var raw = JSON.parse(msg);
                // 后端发送格式: {event: "new_message", data: {senderId, targetId, content, ...}}
                var eventType = raw.event || raw.type;
                var payload = raw.data || raw;
                if (eventType === "new_message") {
                    console.log("📥 [Socket] 收到新消息:", payload);
                    // 保存到本地数据库
                    func.saveMessageToLocal({
                        conversationId: payload.conversationId,
                        senderId: payload.senderId,
                        receiverId: payload.targetId,
                        chatType: payload.chatType || "PRIVATE",
                        content: payload.content,
                        createdAt: payload.createdAt
                    });

                    // 只有当消息属于当前聊天对象时才更新聊天列表
                    var isCurrentChat = false;
                    isCurrentChat = (payload.conversationId === currentChatId);

                    if (isCurrentChat) {
                        var msgContent = payload.content || "";
                        var msgReply = null;
                        var msgMentions = null;
                        try {
                            var parsed = JSON.parse(msgContent);
                            if (parsed && typeof parsed === "object") {
                                if (parsed.body !== undefined) msgContent = parsed.body;
                                if (parsed.reply) msgReply = parsed.reply;
                                if (parsed.mentions) msgMentions = parsed.mentions;
                            }
                        } catch(e) {}
                        var senderName = "";
                        if (payload.sender && typeof payload.sender === "object")
                            senderName = payload.sender.name || "";
                        messageModel.append({
                            "msgId": payload.msgId || payload.id || "",
                            "content": msgContent,
                            "rawContent": payload.content || "",
                            "isMe": payload.senderId === myUserId,
                            "sending": false,
                            "failed": false,
                            "time": payload.createdAt || "",
                            "edited": false,
                            "read": false,
                            "reply": msgReply,
                            "mentions": msgMentions,
                            "senderId": payload.senderId || "",
                            "senderName": senderName
                        });
                    }
                    // 窗口后台或不在当前对话时弹通知
                    if (!window._windowActive || !isCurrentChat) {
                        var senderName = "";
                        if (payload.sender && typeof payload.sender === "object")
                            senderName = payload.sender.name || "";
                        var notificationTitle = "";
                        var notificationBody = "";
                        if (payload.chatType === "GROUP") {
                            notificationTitle = window.currentChatName || "群聊";
                            notificationBody = senderName + ": " + window._previewContent(payload.content || "");
                        } else {
                            notificationTitle = senderName || "消息";
                            notificationBody = window._previewContent(payload.content || "");
                        }
                        desktopNotification.title = notificationTitle;
                        desktopNotification.body = notificationBody;
                        desktopNotification.show();
                    }
                    func.loadContacts(); // 刷新侧边栏预览
                } else if (eventType === "group_destroyed") {
                    console.log("📢 [Socket] 群组已被解散:", payload.groupId);
                    if (window.currentChatId === payload.groupId) {
                        // 当前正在聊的群组被解散了
                        window.currentChatId = "";
                        window.currentChatName = "";
                        window.currentChatType = "PRIVATE";
                    }
                    func.loadContacts(); // 刷新列表
                } else if (eventType === "new_comment") {
                    console.log("💬 [Socket] 收到新评论:", payload);
                    // 如果正在看该帖子的评论，刷新
                    if (timelinePage.expandedPostId === payload.postId) {
                        timelinePage.loadComments(payload.postId);
                    }
                    // 刷新帖子列表以更新评论数
                    timelinePage.loadPosts();
                } else if (eventType === "new_like") {
                    console.log("❤️ [Socket] 收到新点赞:", payload);
                    timelinePage.loadPosts();
                } else if (eventType === "typing") {
                    console.log("⌨️ [Socket] 对方正在输入:", payload.senderName);
                    if (payload.senderId && payload.senderId !== myUserId) {
                        window.typingUserName = (payload.senderId === currentChatId) ? (payload.senderName || "") : "";
                    }
                } else if (eventType === "message_ack") {
                    console.log("✅ [Socket] 收到 ACK:", payload.clientMsgId);
                    func.handleAck(payload.clientMsgId);
                } else if (eventType === "friend_request") {
                    console.log("👤 [Socket] 收到好友请求:", payload);
                    func.loadContacts();
                    leftSidebar.hasPendingRequests = true;
                } else if (eventType === "friend_accepted") {
                    console.log("👤 [Socket] 好友请求被接受:", payload);
                    func.loadContacts();
                    func.loadConversations();
                } else if (eventType === "message_revoked") {
                    console.log("↩️ [WS] 消息被撤回:", payload.msgId);
                    var revokedName = payload.senderName || "某人";
                    for (var i = 0; i < messageModel.count; i++) {
                        if (messageModel.get(i).msgId === payload.msgId) {
                            messageModel.set(i, {
                                "content": revokedName + " 撤回了一条消息",
                                "isMe": false,
                                "sending": false,
                                "failed": false,
                                "time": payload.revokedAt || "",
                                "type": "system"
                            });
                            break;
                        }
                    }
                } else if (eventType === "message_deleted") {
                    console.log("🗑️ [WS] 消息被删除:", payload.msgId);
                    for (var i = 0; i < messageModel.count; i++) {
                        if (messageModel.get(i).msgId === payload.msgId) {
                            messageModel.remove(i);
                            break;
                        }
                    }
                } else if (eventType === "message_edited") {
                    console.log("📝 [WS] 消息被编辑:", payload.msgId);
                    for (var i = 0; i < messageModel.count; i++) {
                        if (messageModel.get(i).msgId === payload.msgId) {
                            messageModel.setProperty(i, "content", payload.content);
                            messageModel.setProperty(i, "edited", true);
                            break;
                        }
                    }
                } else if (eventType === "user_status") {
                    var uid = payload.userId || "";
                    var online = payload.online === true;
                    for (var i = 0; i < contactModel.count; i++) {
                        if (contactModel.get(i).userId === uid || contactModel.get(i).id === uid) {
                            contactModel.setProperty(i, "online", online);
                            break;
                        }
                    }
                } else if (eventType === "conversation_updated") {
                    console.log("🔄 [Socket] 会话更新:", payload);
                    func.loadContacts();
                } else if (eventType === "read_receipt") {
                    console.log("👁️ [Socket] 已读回执:", payload);
                    if (payload.conversationId === window.currentChatId) {
                        for (var i = 0; i < messageModel.count; i++) {
                            if (messageModel.get(i).isMe) {
                                messageModel.setProperty(i, "read", true);
                            }
                        }
                    }
                } else if (eventType === "disconnect") {
                    var reason = payload.reason || "unknown";
                    console.log("🔌 [Socket] 被服务器断开:", reason);
                    window.myToken = "";
                    disconnectDialog.reason = reason;
                    disconnectDialog.open();
                } else if (eventType === "error") {
                    var reason = payload.reason || "";
                    console.log("❌ [Socket] 服务器错误:", reason);
                    if (reason === "banned") {
                        bannedDialog.open();
                    }
                }
            } catch(e) {
                console.error("解析数据失败: " + e);
            }
        }
    }

    Timer {
        id: reconnectTimer
        repeat: false
        onTriggered: {
            if (window.myToken && window.myToken !== "") {
                console.log("🔄 [Socket] 正在重连...");
                socket.url = window.socketUrl;
                if (!socket.active) socket.active = true;
            }
        }
    }

    // ACK 超时检测
    Timer {
        id: ackTimer
        property string clientMsgId: ""
        interval: func.ackTimeoutMs
        onTriggered: {
            if (clientMsgId && func.pendingAcks[clientMsgId] !== undefined) {
                var idx = func.pendingAcks[clientMsgId];
                delete func.pendingAcks[clientMsgId];
                if (idx >= 0 && idx < messageModel.count) {
                    messageModel.setProperty(idx, "sending", false);
                    messageModel.setProperty(idx, "failed", true);
                }
            }
        }
    }

    // --- 主界面容器 ---
    Rectangle {
        anchors.fill: parent
        color: window.bgColor
        border.color: window.primaryColor
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // 1. 自定义标题栏（始终可见）
            CustomTitleBar {
                id: titleBar
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                windowRoot: window
                onLogoutClicked: handleLogout()
            }

            // 2. 内容主体区（标题栏下方）
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // 登录/注册层（未登录时显示）
                Loader {
                    id: authLoader
                    anchors.fill: parent
                    visible: window.myUserId === ""
                    source: (window.myUserId !== "") ? "" : "ServerSelect.qml"
                }

                Connections {
                    target: authLoader.item
                    function onServerConfirmed(url) {
                        window.serverUrl = url;
                        authLoader.source = "Login.qml";
                    }
                    function onGoToRegister() {
                        authLoader.source = "Register.qml";
                    }
                    function onLoginSucceeded(user, url) {
                        handleLoginDone(user, url);
                    }
                    function onBackToLogin() {
                        authLoader.source = "Login.qml";
                    }
                }

                // 🟢 桌面布局：左侧边栏 + 右侧内容
                RowLayout {
                    anchors.fill: parent
                    spacing: 0
                    visible: window.myUserId !== "" && !window.isMobile

                    // 左侧：我页面（侧边栏）
                    SideBar {
                        id: leftSidebar
                        Layout.preferredWidth: 200
                        Layout.fillHeight: true
                        window: window
                        func: func
                        myUserId: window.myUserId
                        myUserName: window.myUserName
                        myFriendCode: window.myFriendCode
                        myAvatar: ""
                        myBio: window.myBio || ""
                        myRole: window.myRole
                        onPageChanged: (page) => {
                            if (page === 0) {
                                rightContentStack.currentIndex = 0;
                            } else if (page === 1) {
                                rightContentStack.currentIndex = 1;
                            } else if (page === 3) {
                                deviceManageDialog.open();
                                return;
                            } else if (page === 4) {
                                adminPanelDialog.open();
                                return;
                            } else {
                                rightContentStack.currentIndex = 2;
                            }
                        }
                        onShowFriendRequests: showFriendRequestsDialog.open()
                        onOpenAdminPanel: adminPanelDialog.open()
                    }

                    // 右侧：内容区域（StackView 切换）
                    StackLayout {
                        id: rightContentStack
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        currentIndex: 0

                        // 0. 聊天页面（联系人列表 + 聊天界面）
                        RowLayout {
                            spacing: 0

                            // 联系人列表
                            ContactList {
                                Layout.preferredWidth: 300
                                Layout.fillHeight: true
                                modelData: contactModel
                                myFriendCode: window.myFriendCode
                                currentId: window.currentChatId
                                isMobile: false
                                onUserSelected: (uid, name, msg) => {
                                    var chatType = (msg && msg.type) || "PRIVATE";
                                    func.openChat(uid, name, chatType);
                                    if (msg && msg.convId) func.markAsRead(msg.convId);
                                }
                                onSearchClicked: searchDialog.open()
                                onAddContactClicked: addContactDialog.open()
                                onFriendRequestsClicked: showFriendRequestsDialog.open()
                                onJoinGroupClicked: joinGroupDialog.open()
                                onCreateGroupClicked: createGroupDialog.open()
                                onLogoutClicked: handleLogout()
                                onPinToggled: (convId) => func.togglePin(convId, false)
                                onMuteToggled: (convId) => func.toggleMute(convId, false)
                            }

                            // 聊天界面

                                                        ChatInterface {

                                                            Layout.fillWidth: true

                                                            Layout.fillHeight: true

                                                            chatName: window.currentChatName

                                                            chatType: window.currentChatType

                                                            chatId: String(window.currentChatId)

                                                            modelData: messageModel

                                                            visible: window.currentChatId !== ""

                                                            onSendMessage: (text) => func.sendMessage(text)

                                                            onOpenGroupManage: {

                                                                groupManageDialog.groupId = String(window.currentChatId);

                                                                groupManageDialog.groupName = window.currentChatName;

                                                                groupManageDialog.open();

                            

                                                                // 先获取群组详细信息

                                                                func.getGroupInfo(window.currentChatId, function(result) {

                                                                    if (result.error) {

                                                                        console.error("获取群组信息失败:", result.error);

                                                                    } else {

                                                                        groupManageDialog.groupCode = result.groupCode || "";

                                                                        groupManageDialog.announcement = result.announcement || "";
                        groupManageDialog.isAdmin = result.isAdmin || result.role === "ADMIN" || result.role === "OWNER" || false;
                        groupManageDialog.isOwner = result.role === "OWNER" || false;

                    }

                        
                                                                });

                            

                                                                // 然后刷新成员列表

                                                                groupManageDialog.refreshMembers();

                                                            }

                                                        }
                        }

                        // 1. Timeline 页面
                        TimelinePage {
                            id: timelinePage
                            currentChannel: "PUBLIC"
                            currentUserId: window.myUserId
                        }

                        // 2. 我的详细页面
                        MyProfile {
                            window: window
                            func: func
                            myUserId: window.myUserId
                            myUserName: window.myUserName
                            myFriendCode: window.myFriendCode
                            myAvatar: window.myAvatar || ""
                            myBio: window.myBio || ""
                        }
                    }
                }

                // 📱 手机布局：堆栈模式
                StackView {
                    id: mobileStack
                    anchors.fill: parent
                    visible: window.myUserId !== "" && window.isMobile
                    initialItem: mobileContactComp
                }
            }
        }

        // --- 手机端动态组件 ---
        Component {
            id: mobileContactComp
            ContactList {
                modelData: contactModel
                myFriendCode: window.myFriendCode
                currentId: window.currentChatId
                isMobile: true  // 移动端
                onUserSelected: (uid, name, msg) => {
                    var chatType = (msg && msg.type) || "PRIVATE";
                    func.openChat(uid, name, chatType);
                    mobileStack.push(mobileChatComp);
                }
                onAddContactClicked: addContactDialog.open()
                onFriendRequestsClicked: showFriendRequestsDialog.open()
                onJoinGroupClicked: joinGroupDialog.open()
                onCreateGroupClicked: createGroupDialog.open()
                onLogoutClicked: handleLogout()
            }
        }

        Component {
            id: mobileChatComp
            ChatInterface {
                chatName: window.currentChatName
                chatType: window.currentChatType
                chatId: String(window.currentChatId)
                modelData: messageModel
                onSendMessage: (text) => func.sendMessage(text)
                onOpenGroupManage: {
                    groupManageDialog.groupId = String(window.currentChatId);
                    groupManageDialog.groupName = window.currentChatName;
                    groupManageDialog.open();

                    // 先获取群组详细信息
                    func.getGroupInfo(window.currentChatId, function(result) {
                        if (result.error) {
                            console.error("获取群组信息失败:", result.error);
                        } else {
                            groupManageDialog.groupCode = result.groupCode || "";
                            groupManageDialog.announcement = result.announcement || "";
                            groupManageDialog.isAdmin = result.isAdmin || result.role === "ADMIN" || result.role === "OWNER" || false;
                            groupManageDialog.isOwner = result.role === "OWNER" || false;
                        }
                    });

                    // 然后刷新成员列表
                    groupManageDialog.refreshMembers();
                }
            }
        }

        Item {
            focus: true
            Keys.enabled: window.isMobile // 只有手机模式开启
            Keys.onReleased: (event) => {
                if (event.key === Qt.Key_Back || event.key === Qt.Key_Escape) {
                    // 如果手机模式下的 StackView 还在聊天页（深度 > 1）
                    if (window.isMobile && mobileStack.depth > 1) {
                        mobileStack.pop();
                        event.accepted = true; // 拦截成功，不再外传
                        console.log("🎬 彩蛋触发：拦截了一次炸退！");
                    } else {
                        // 已经在主页了，不拦截，正常退出
                        event.accepted = false;
                    }
                }
            }
        }

        // --- 弹窗：好友请求列表 ---
        Dialog {
            id: showFriendRequestsDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: 360
            modal: true
            title: "好友请求"

            background: Rectangle {
                radius: 10
                color: window.surfaceColor
                border.color: window.primaryColor
            }

            contentItem: ColumnLayout {
                spacing: 10
                ListView {
                    id: friendRequestList
                    Layout.preferredHeight: 300
                    Layout.fillWidth: true
                    clip: true
                    model: ListModel { id: friendRequestModel }
                    delegate: Rectangle {
                        width: parent.width
                        height: 60
                        color: "transparent"
                        border.color: window.dividerColor
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 10
                            spacing: 10
                            Rectangle {
                                width: 40; height: 40; radius: 20
                                color: window.primaryColor
                                Text {
                                    anchors.centerIn: parent
                                    text: model.fromUserName ? model.fromUserName[0].toUpperCase() : "?"
                                    color: "white"; font.bold: true
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { text: model.fromUserName || "未知"; font.bold: true; color: window.textColor }
                                Text { text: model.createdAt || ""; font.pixelSize: 11; color: window.subtitleColor }
                            }
                            Button {
                                text: "接受"
                                contentItem: Text { text: "接受"; color: "white" }
                                background: Rectangle { radius: 5; color: "#4caf50" }
                                onClicked: {
                                    func.acceptFriendRequest(model.id, function(res) {
                                        friendRequestModel.remove(index)
                                        if (friendRequestModel.count === 0)
                                            showFriendRequestsDialog.close()
                                    })
                                }
                            }
                            Button {
                                text: "拒绝"
                                contentItem: Text { text: "拒绝"; color: "white" }
                                background: Rectangle { radius: 5; color: "#f44336" }
                                onClicked: {
                                    func.rejectFriendRequest(model.id, function(res) {
                                        friendRequestModel.remove(index)
                                        if (friendRequestModel.count === 0)
                                            showFriendRequestsDialog.close()
                                    })
                                }
                            }
                        }
                    }
                }
                Text {
                    text: "暂无待处理的请求"
                    visible: friendRequestModel.count === 0
                    color: window.subtitleColor
                    Layout.alignment: Qt.AlignCenter
                    Layout.preferredHeight: 60
                }
                Button {
                    text: "关闭"
                    Layout.alignment: Qt.AlignRight
                    onClicked: showFriendRequestsDialog.close()
                }
            }

            onAboutToShow: {
                friendRequestModel.clear()
                leftSidebar.hasPendingRequests = false
                func.loadFriendRequests(function(data) {
                    for (var i in data) {
                        friendRequestModel.append(data[i])
                    }
                })
            }
        }

        // --- 弹窗：添加好友 ---
        Dialog {
            id: addContactDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            modal: true
            title: "添加用户"

            background: Rectangle {
                radius: 10;
                color: window.surfaceColor;
                border.color: window.primaryColor
            }

            contentItem: ColumnLayout {
                spacing: 15
                TextField {
                    id: friendCodeInput
                    placeholderText: "输入 MOMO-XXXXXX"
                    color: window.textColor
                    placeholderTextColor: window.subtitleColor
                    background: Rectangle { color: window.surfaceVariantColor; radius: 5 }
                }
                Text {
                    id: addFriendError
                    text: ""
                    color: "#f44336"
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    visible: text !== ""
                    Layout.fillWidth: true
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    Button {
                        text: "取消"
                        background: Rectangle {
                            radius: 5
                            color: parent.pressed ? window.dividerColor : (parent.hovered ? window.surfaceVariantColor : window.surfaceVariantColor)
                        }
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: addContactDialog.close()
                    }
                    Button {
                        text: "添加"
                        background: Rectangle {
                            radius: 5
                            color: parent.pressed ? Qt.darker(window.primaryColor, 1.1) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.1) : window.primaryColor)
                        }
                        contentItem: Text {
                            text: parent.text
                            color: window.surfaceColor
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: {
                            addFriendError.text = "";
                            func.sendFriendRequest(friendCodeInput.text, function(result) {
                                if(result.error) {
                                    console.error("请求失败:", result.error);
                                    addFriendError.text = result.error;
                                } else {
                                    addContactDialog.close();
                                }
                            });
                        }
                    }
                }
            }
        }

        // --- 弹窗：搜索 ---
        Dialog {
            id: searchDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: 400
            height: 500
            modal: true
            title: "搜索"

            background: Rectangle {
                radius: 10
                color: window.surfaceColor
                border.color: window.primaryColor
            }

            contentItem: ColumnLayout {
                spacing: 10
                TextField {
                    id: searchInput
                    Layout.fillWidth: true
                    placeholderText: "搜索用户、群组、消息..."
                    color: window.textColor
                    placeholderTextColor: window.subtitleColor
                    background: Rectangle { color: window.surfaceVariantColor; radius: 5 }
                    onTextChanged: {
                        searchTimer.restart();
                    }
                }

                Timer {
                    id: searchTimer
                    interval: 500
                    onTriggered: {
                        var q = searchInput.text.trim();
                        if (q === "") {
                            searchResultsModel.clear();
                            return;
                        }
                        func.search(q, function(result) {
                            searchResultsModel.clear();
                            if (result.users) {
                                result.users.forEach(function(u) {
                                    searchResultsModel.append({ type: "user", id: u.id, name: u.name, subtitle: u.friendCode || u.id || "" });
                                });
                            }
                            if (result.groups) {
                                result.groups.forEach(function(g) {
                                    searchResultsModel.append({ type: "group", id: g.id, name: g.name, subtitle: "群组" });
                                });
                            }
                            if (result.messages) {
                                result.messages.forEach(function(m) {
                                    var sender = m.sender || {};
                                    var senderName = sender.name || m.senderName || "?";
                                    searchResultsModel.append({ type: "message", id: m.conversationId || m.id, name: m.content || "", subtitle: senderName + " · " + (m.createdAt || ""), extra: senderName });
                                });
                            }
                        });
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: ListModel { id: searchResultsModel }
                    delegate: Rectangle {
                        width: parent.width
                        height: 50
                        color: window.surfaceColor
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 10
                            Rectangle {
                                width: 36; height: 36; radius: 18
                                color: model.type === "group" ? window.primaryColor : window.surfaceVariantColor
                                Text {
                                    text: model.type === "group" ? "👥" : (model.name[0] || "?")
                                    anchors.centerIn: parent
                                    color: window.textColor
                                }
                            }
                            ColumnLayout {
                                Label { text: model.name; font.bold: true; color: window.textColor }
                                Label { text: model.subtitle; font.pixelSize: 11; color: window.textSecondaryColor }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (model.type === "user") {
                                    func.openChat(model.id, model.name, "PRIVATE");
                                    searchDialog.close();
                                }
                            }
                        }
                    }
                }

                Button {
                    Layout.alignment: Qt.AlignRight
                    text: "关闭"
                    background: Rectangle {
                        radius: 5
                        color: parent.pressed ? window.dividerColor : window.surfaceVariantColor
                    }
                    contentItem: Text {
                        text: parent.text
                        color: window.textColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: searchDialog.close()
                }
            }
        }

        // --- 弹窗：加入群组 ---
        Dialog {
            id: joinGroupDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            modal: true
            title: "加入群组"

            background: Rectangle {
                radius: 10;
                color: window.surfaceColor;
                border.color: window.primaryColor
            }

            contentItem: ColumnLayout {
                spacing: 15
                TextField {
                    id: groupCodeInput
                    placeholderText: "输入群邀请码"
                    color: window.textColor
                    placeholderTextColor: window.subtitleColor
                    background: Rectangle { color: window.surfaceVariantColor; radius: 5 }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    Button {
                        text: "取消"
                        background: Rectangle {
                            radius: 5
                            color: parent.pressed ? window.dividerColor : (parent.hovered ? window.surfaceVariantColor : window.surfaceVariantColor)
                        }
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: joinGroupDialog.close()
                    }
                    Button {
                        text: "加入"
                        background: Rectangle {
                            radius: 5
                            color: parent.pressed ? Qt.darker(window.primaryColor, 1.1) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.1) : window.primaryColor)
                        }
                        contentItem: Text {
                            text: parent.text
                            color: window.surfaceColor
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: {
                            func.searchAndJoinGroup(groupCodeInput.text, function(result) {
                                if(result.error) {
                                    console.error("加入群组失败:", result.error);
                                } else {
                                    joinGroupDialog.close();
                                }
                            });
                        }
                    }
                }
            }
        }

        // --- 弹窗：创建群组 ---
        CreateGroup {
            id: createGroupDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2

            Component.onCompleted: {
                // 加载好友列表
                var friends = [];
                for (var i = 0; i < contactModel.count; i++) {
                    var item = contactModel.get(i);
                    if (item.chatType === "PRIVATE") {
                        friends.push({
                            userId: item.userId,
                            userName: item.userName
                        });
                    }
                }
                createGroupDialog.friendList = friends;
            }

            onCreateGroup: (groupName, memberIds) => {
                func.createGroup(groupName, memberIds, function(result) {
                    if (result.error) {
                        console.error("创建群组失败:", result.error);
                    } else {
                        console.log("创建群组成功:", result);
                        createGroupDialog.close();
                    }
                });
            }
        }

        // --- 弹窗：设备管理 ---
        DeviceManage {
            id: deviceManageDialog
            window: window
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
        }

        // --- 弹窗：管理员面板 ---
        AdminPanel {
            id: adminPanelDialog
            window: window
            func: func
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
        }

        // --- 弹窗：用户卡片 ---
        UserCard {
            id: userCard
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
        }

        // --- 弹窗：群组管理 ---
        GroupManage {
            id: groupManageDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2

            Component.onCompleted: {
                groupManageDialog.currentUserId = window.myUserId;
            }

            onRefreshMembers: {
                func.getGroupMembers(window.currentChatId, function(result) {
                    if (result.error) {
                        console.error("获取群成员失败:", result.error);
                    } else {
                        groupManageDialog.members = result.members || [];
                    }
                });
            }

            onUpdateAnnouncement: (announcement) => {
                func.updateGroupAnnouncement(window.currentChatId, announcement, function(result) {
                    if (result.error) {
                        console.error("更新群公告失败:", result.error);
                    } else {
                        console.log("更新群公告成功:", result);
                    }
                });
            }

            onKickMember: (memberId) => {
                func.kickFromGroup(window.currentChatId, memberId, function(result) {
                    if (result.error) {
                        console.error("踢人失败:", result.error);
                    } else {
                        groupManageDialog.refreshMembers();
                    }
                });
            }

            onLeaveGroup: {
                func.leaveGroup(window.currentChatId, function(result) {
                    if (result.error) {
                        console.error("退出群组失败:", result.error);
                    } else {
                        groupManageDialog.close();
                        window.currentChatId = "";
                        window.currentChatName = "";
                        window.currentChatType = "PRIVATE";
                        func.loadContacts();
                    }
                });
            }

        onDestroyGroup: {
            func.destroyGroup(window.currentChatId, function(result) {
                if (result.error) {
                    console.error("解散群组失败:", result.error);
                } else {
                    groupManageDialog.close();
                    window.currentChatId = "";
                    window.currentChatName = "";
                    window.currentChatType = "PRIVATE";
                    func.loadContacts();
                }
            });
        }

        onChangeMemberRole: (targetUserId, newRole) => {
            var xhr = func.createXHR();
            xhr.open("PUT", window.serverUrl + "/api/groups/" + window.currentChatId + "/role");
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    groupManageDialog.refreshMembers();
                }
            };
            xhr.send(JSON.stringify({"targetUserId": targetUserId, "role": newRole}));
        }
        }

        // --- 弹窗：被服务器断开 ---
        Dialog {
            id: disconnectDialog
            property string reason: ""
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: 300
            title: "连接被断开"
            standardButtons: Dialog.Ok
            contentItem: Text { text: "原因: " + disconnectDialog.reason }
            onAccepted: handleLogout()
        }

        // --- 弹窗：被封禁 ---
        Dialog {
            id: bannedDialog
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: 300
            title: "账号被封禁"
            standardButtons: Dialog.Ok
            contentItem: Text { text: "你的账号已被封禁，无法使用此服务。" }
            onAccepted: handleLogout()
        }
    }
}