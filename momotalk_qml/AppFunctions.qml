import QtQuick

Item {
    id: appFunc
    property var window
    property var contactModel
    property var messageModel
    property var socketApi: null
    property int _msgCounter: 0


    Timer {
        id: retryTimer
        interval: 3000
        running: false
        repeat: false
        property var callback
        onTriggered: {
            if (callback) callback();
            running = false;
        }
    }

    // 本地消息存储 (内存中)
    property var localMessages: {}

    // 解包后端响应，返回 data 字段（后端返回 {success, data} 格式）
    function unwrapResponse(responseText) {
        try {
            var resp = JSON.parse(responseText);
            if (resp && resp.hasOwnProperty("success") && resp.hasOwnProperty("data")) {
                return resp.data;
            }
            return resp;
        } catch(e) {
            console.error("❌ 解析响应失败:", e);
            return null;
        }
    }

    // 初始化本地存储
    function initDatabase() {
        localMessages = {};
        console.log("✅ [本地存储] 初始化完成 (使用内存存储)");
    }

    // 保存消息到本地
    function saveMessageToLocal(msg) {
        var chatKey = msg.conversationId || getChatKey(msg.senderId, msg.receiverId, msg.chatType || "PRIVATE");
        if (!localMessages[chatKey]) {
            localMessages[chatKey] = [];
        }

        // 检查是否已存在 (避免重复)
        var exists = false;
        for (var i = 0; i < localMessages[chatKey].length; i++) {
            if (localMessages[chatKey][i].senderId === msg.senderId &&
                localMessages[chatKey][i].receiverId === msg.receiverId &&
                localMessages[chatKey][i].createdAt === msg.createdAt) {
                exists = true;
                break;
            }
        }

        if (!exists) {
            localMessages[chatKey].push(msg);
            if (localMessages[chatKey].length > 500) {
                localMessages[chatKey].shift();
            }
            // 按时间排序
            localMessages[chatKey].sort(function(a, b) {
                return new Date(a.createdAt) - new Date(b.createdAt);
            });
            console.log("💾 [保存消息] chatKey:", chatKey, "senderId:", msg.senderId, "createdAt:", msg.createdAt);
        } else {
            console.log("💾 [跳过重复] chatKey:", chatKey, "senderId:", msg.senderId, "createdAt:", msg.createdAt);
        }
        console.log("💾 [当前条数]", chatKey, "→", localMessages[chatKey].length);
    }

    // 从本地加载聊天记录
    function loadHistoryFromLocal(targetId, chatType) {
        if (!localMessages) {
            localMessages = {};
        }
        var chatKey = targetId;
        console.log("📂 [读取本地] chatKey:", chatKey, "已有keys:", Object.keys(localMessages));
        if (!localMessages[chatKey]) {
            console.log("📂 [读取本地] 该key无数据, 返回空数组");
            return [];
        }
        console.log("📂 [读取本地] 找到", localMessages[chatKey].length, "条消息");
        return localMessages[chatKey];
    }

    // 生成聊天键
    function getChatKey(userId1, userId2, chatType) {
        if (chatType === "GROUP") {
            // 群聊的 key 使用 groupId
            return "GROUP_" + userId2;
        } else {
            // 私聊的 key 使用两个用户ID排序
            var ids = [userId1, userId2].sort();
            return "PRIVATE_" + ids[0] + "_" + ids[1];
        }
    }

    // AppFunctions.qml 内部的发送函数
    // 5. 开启聊天 (给 Main.qml 调用的接口)
    function openChat(uid, name, chatType) {
        console.log("📱 [打开聊天] uid:", uid, "name:", name, "chatType:", chatType);
        console.log("📱 [打开聊天] uid类型:", typeof uid, "uid值:", JSON.stringify(uid));
        window.currentChatId = String(uid);
        window.currentChatName = name;
        window.currentChatType = chatType || "PRIVATE";
        console.log("📱 [打开聊天] 设置后 currentChatId:", window.currentChatId);
        // 直接调用你写好的加载历史函数
        loadHistory();
    }

    // ACK 跟踪: clientMsgId -> msgIndex
    property var pendingAcks: ({})
    property int ackTimeoutMs: 5000
    property var _replyTo: null
    property var _replyPreview: ""

    function generateClientMsgId() {
        _msgCounter = (_msgCounter + 1) % 1000000;
        return Date.now() + "_" + _msgCounter;
    }

    function handleAck(clientMsgId) {
        var idx = pendingAcks[clientMsgId];
        if (idx !== undefined && idx >= 0 && idx < messageModel.count) {
            messageModel.setProperty(idx, "sending", false);
            messageModel.setProperty(idx, "failed", false);
            delete pendingAcks[clientMsgId];
        }
    }

    function sendMessage(text) {
        if (!text || text.trim() === "") return;

        console.log("📤 [发送消息] 目标:", window.currentChatId);

        var msgIndex = messageModel.count;

        // 构建消息内容（支持 reply 和 mentions）
        var messageBody = text;
        var rawContent = text;
        try {
            var msgObj = { "body": text };
            if (_replyTo) {
                msgObj.reply = _replyTo;
                rawContent = JSON.stringify(msgObj);
            }
            // 检测 @mentions
            var mentionRegex = /@(\S+)/g;
            var mentionMatch;
            var mentionsList = [];
            while ((mentionMatch = mentionRegex.exec(text)) !== null) {
                mentionsList.push({ "name": mentionMatch[1] });
            }
            if (mentionsList.length > 0) {
                msgObj.mentions = mentionsList;
                rawContent = JSON.stringify(msgObj);
            }
        } catch(e) {}

        // 乐观更新
        messageModel.append({
            "content": messageBody,
            "rawContent": rawContent,
            "isMe": true,
            "sending": true,
            "failed": false,
            "time": new Date().toISOString(),
            "edited": false,
            "read": false,
            "reply": _replyTo,
            "mentions": null,
            "senderId": myUserId,
            "senderName": myUserName || ""
        });

        _replyTo = null;
        _replyPreview = "";

        var clientMsgId = generateClientMsgId();

        // 通过 WebSocket 发送
        if (socket && socket.status === WebSocket.Open) {
            pendingAcks[clientMsgId] = msgIndex;
            socket.sendTextMessage(JSON.stringify({
                "event": "message",
                "data": {
                    "clientMsgId": clientMsgId,
                    "conversationId": String(window.currentChatId),
                    "content": rawContent
                }
            }));
            console.log("📤 [发送消息] WS 发送, clientMsgId:", clientMsgId);

            // 超时检测
            ackTimer.clientMsgId = clientMsgId;
            ackTimer.restart();
        } else {
            // WS 未连接，HTTP 降级
            console.log("📤 [发送消息] WS 未连接，使用 HTTP");
            httpSend(rawContent, msgIndex, 0);
        }
    }

    function httpSend(text, msgIndex, attempt) {
        var maxRetries = 3;
        var xhr = new XMLHttpRequest();
        var done = false;
        xhr.open("POST", window.serverUrl + "/api/messages");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && !done) {
                done = true;
                if (xhr.status === 200) {
                    if (msgIndex < messageModel.count) {
                        messageModel.setProperty(msgIndex, "sending", false);
                    }
                } else if (attempt < maxRetries - 1) {
                    retryTimer.callback = function() { httpSend(text, msgIndex, attempt + 1); };
                    retryTimer.running = true;
                } else {
                    if (msgIndex < messageModel.count) {
                        messageModel.setProperty(msgIndex, "sending", false);
                        messageModel.setProperty(msgIndex, "failed", true);
                    }
                }
            }
        };
        xhr.send(JSON.stringify({
            "conversationId": String(window.currentChatId),
            "content": text,
            "messageType": "TEXT"
        }));
    }

    function retryMessage(index, content) {
        if (index < 0 || index >= messageModel.count) return;
        messageModel.remove(index);
        sendMessage(content);
    }

    function setReplyTo(msgId, senderName, content) {
        _replyTo = { "messageId": msgId, "preview": content.substring(0, 80) };
        _replyPreview = senderName + ": " + content.substring(0, 80);
    }

    function cancelReply() {
        _replyTo = null;
        _replyPreview = "";
    }

    // 登录 (新 API: /api/auth/login)
    function login(name, password, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/auth/login");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    var resp = JSON.parse(xhr.responseText);
                    // 后端返回 {success: true, data: {id, name, token, friendCode}}
                    if (resp.success && resp.data) {
                        callback(resp.data);
                    } else if (resp.error) {
                        callback({ error: resp.error.message || "登录失败" });
                    } else {
                        callback(resp);
                    }
                } else {
                    // 尝试从响应体解析错误信息
                    var errorMsg = "登录失败: " + xhr.status;
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) {
                            errorMsg = errResp.error.message;
                        }
                    } catch(e) {}
                    callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "name": name, "password": password }));
    }

    // 注册 (新 API: /api/auth/register)
    function register(name, password, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/auth/register");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 201) {
                    var resp = JSON.parse(xhr.responseText);
                    // 后端返回 {success: true, data: {id, name, friendCode}}
                    if (resp.success && resp.data) {
                        callback(resp.data);
                    } else if (resp.error) {
                        callback({ error: resp.error.message || "注册失败" });
                    } else {
                        callback(resp);
                    }
                } else {
                    // 尝试从响应体解析错误信息
                    var errorMsg = "注册失败: " + xhr.status;
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) {
                            errorMsg = errResp.error.message;
                        }
                    } catch(e) {}
                    callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "name": name, "password": password }));
    }

    // 加载会话列表 (新 API: /api/conversations)
    function loadConversations() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/conversations");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                console.log("📋 [会话列表] 响应:", xhr.responseText);
                var data = unwrapResponse(xhr.responseText);
                if (!data) return;
                contactModel.clear();
                for (var i in data) {
                    var peer = data[i].peer || {};
                    var lastMessage = data[i].lastMessage;
                    contactModel.append({
                        "id": data[i].id,
                        "userId": peer.id || "",
                        "type": data[i].type || "PRIVATE",
                        "targetId": peer.id || "",
                        "convId": data[i].id,
                        "name": peer.name || "",
                        "avatar": peer.avatar || "",
                        "lastMsgContent": lastMessage ? (lastMessage.content || "") : "",
                        "lastMsgTime": lastMessage ? (lastMessage.createdAt || "") : "",
                        "pinned": data[i].pinned || false,
                        "muted": data[i].muted || false,
                        "online": false,
                        "unreadCount": data[i].unreadCount || 0,
                        "updatedAt": data[i].updatedAt || ""
                    });
                }
            }
        };
        xhr.send();
    }

    // 兼容旧接口名
    function loadContacts() {
        loadFriends();
    }

    // 发送好友请求 (新 API: /api/friends/request)
    function sendFriendRequest(friendCode, callback) {
        console.log("🔍 [好友请求] 发送, friendCode:", friendCode);
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/friends/request");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    if(callback) callback({ success: true });
                } else {
                    var errorMsg = "请求失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "friendCode": friendCode }));
    }

    // 获取待处理的好友请求
    function loadFriendRequests(callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/friends/requests");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    var data = unwrapResponse(xhr.responseText);
                    if (callback) callback(data || []);
                } else {
                    if (callback) callback([]);
                }
            }
        };
        xhr.send();
    }

    // 接受好友请求
    function acceptFriendRequest(requestId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/friends/accept");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    loadContacts();
                    loadConversations();
                    if (callback) callback({ success: true });
                } else {
                    if (callback) callback({ error: "接受失败" });
                }
            }
        };
        xhr.send(JSON.stringify({ "requestId": requestId }));
    }

    // 拒绝好友请求
    function rejectFriendRequest(requestId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/friends/reject");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    if (callback) callback({ success: true });
                } else {
                    if (callback) callback({ error: "拒绝失败" });
                }
            }
        };
        xhr.send(JSON.stringify({ "requestId": requestId }));
    }

    // 获取好友列表 (新 API: /api/friends/list)
    // AppFunctions.qml 内部
    function loadFriends() {
        console.log("👥 [好友列表] 开始加载...");
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/friends/list");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    var data = unwrapResponse(xhr.responseText);
                    if (!data) return;
                    console.log("👥 [好友列表] API返回数据:", JSON.stringify(data));
                    contactModel.clear();
                    for (var i in data) {
                        contactModel.append({
                            "id": data[i].userId || data[i].id,
                            "type": "PRIVATE",
                            "targetId": data[i].userId || data[i].id,
                            "convId": data[i].conversationId || "",
                            "name": data[i].userName || data[i].name,
                            "avatar": data[i].avatar || "",
                            "lastMsgContent": "",
                            "lastMsgTime": "",
                            "online": false,
                            "unreadCount": 0,
                            "updatedAt": "",
                            "friendCode": data[i].friendCode || ""
                        });
                    }
                    console.log("👥 [好友列表] 加载完成, 共", contactModel.count, "个好友");
                }
            }
        };
        xhr.send();
    }

    // 发送私聊消息 (新 API: /api/chat/send)
    function sendPrivateMessage(targetId, content, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/chat/send");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                console.log("📤 [发送消息] 目标:", targetId, "状态:", xhr.status);
                if (xhr.status === 200) {
                    loadContacts(); // 刷新列表
                    if(callback) callback(unwrapResponse(xhr.responseText));
                } else {
                    if(callback) callback({ error: "发送失败" });
                }
            }
        };
        xhr.send(JSON.stringify({
            "type": "PRIVATE",
            "targetId": targetId,
            "content": content
        }));
    }

    // 加载聊天历史 (先本地加载，再从服务器同步)
    function loadHistory() {
        var targetId = window.currentChatId;
        var chatType = window.currentChatType;
        if (!targetId) return;
        loadHistoryInternal(targetId, chatType, false);
    }

    function loadMoreMessages() {
        var targetId = window.currentChatId;
        var chatType = window.currentChatType;
        if (!targetId) return;
        if (window._isLoadingHistory) return;
        window._isLoadingHistory = true;
        loadHistoryInternal(targetId, chatType, true);
    }

    property var _loadMoreCallback: null

    function loadHistoryInternal(targetId, chatType, more) {
        console.log("📂 [加载历史] 开始加载, targetId:", targetId, "chatType:", chatType, "more:", more);
        console.log("📂 [加载历史] myUserId:", window.myUserId);
        var myUserId = window.myUserId;

        // 1. 先从本地加载
        if (!more) messageModel.clear();
        var localMessages = loadHistoryFromLocal(targetId, chatType || "PRIVATE");
        localMessages.forEach(function(msg) {
            var content = msg.content || "";
            var replyData = null;
            var mentionsData = null;
            // 尝试从 JSON content 中提取 reply 和 mentions
            try {
                var parsed = JSON.parse(content);
                if (parsed && typeof parsed === "object") {
                    if (parsed.body !== undefined) content = parsed.body;
                    if (parsed.reply) replyData = parsed.reply;
                    if (parsed.mentions) mentionsData = parsed.mentions;
                }
            } catch(e) {}
            messageModel.append({
                "msgId": msg.msgId || "",
                "content": content,
                "rawContent": msg.content || "",
                "isMe": String(msg.senderId) === String(myUserId),
                "sending": false,
                "failed": false,
                "time": msg.createdAt || "",
                "edited": false,
                "read": false,
                "reply": replyData,
                "mentions": mentionsData,
                "senderId": msg.senderId || "",
                "senderName": msg.senderName || ""
            });
        });
        console.log("📂 [本地历史] 加载完成, 条数:", messageModel.count);

        // 2. 从服务器拉取历史记录
        var limit = more ? 30 : 50;
        var url = window.serverUrl + "/api/messages/" + targetId + "?limit=" + limit;
        if (more && messageModel.count > 0) {
            var oldestId = messageModel.get(0).msgId;
            if (oldestId) url += "&lastId=" + oldestId;
        }
        console.log("🌐 [服务器历史] 请求URL:", url);
        var xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                console.log("🌐 [服务器历史] 请求完成, 状态码:", xhr.status);
                if (xhr.status === 200) {
                    try {
                        var data = unwrapResponse(xhr.responseText);
                        console.log("🌐 [服务器历史] 同步完成, 条数:", data.length);

                        // 保存到本地并更新显示
                        data.forEach(function(msg) {
                            saveMessageToLocal({
                                conversationId: msg.conversationId,
                                senderId: msg.senderId,
                                receiverId: msg.receiverId || targetId,
                                chatType: chatType || "PRIVATE",
                                content: msg.content,
                                msgId: msg.id || "",
                                createdAt: msg.createdAt
                            });
                        });

                        if (more) {
                            // 追加到前面（更旧的消息）
                            data.reverse().forEach(function(msg) {
                                var content = msg.content || "";
                                var replyData = null;
                                var mentionsData = null;
                                try {
                                    var parsed = JSON.parse(content);
                                    if (parsed && typeof parsed === "object") {
                                        if (parsed.body !== undefined) content = parsed.body;
                                        if (parsed.reply) replyData = parsed.reply;
                                        if (parsed.mentions) mentionsData = parsed.mentions;
                                    }
                                } catch(e) {}
                                messageModel.insert(0, {
                                    "msgId": msg.id || "",
                                    "content": content,
                                    "rawContent": msg.content || "",
                                    "isMe": String(msg.senderId) === String(myUserId),
                                    "sending": false,
                                    "failed": false,
                                    "time": msg.createdAt || "",
                                    "edited": false,
                                    "read": false,
                                    "reply": replyData,
                                    "mentions": mentionsData,
                                    "senderId": msg.senderId || "",
                                    "senderName": msg.senderName || ""
                                });
                            });
                        } else {
                            // 重新加载本地数据（确保去重和排序）
                            messageModel.clear();
                            localMessages = loadHistoryFromLocal(targetId, chatType || "PRIVATE");
                            localMessages.forEach(function(msg) {
                                var content = msg.content || "";
                                var replyData = null;
                                var mentionsData = null;
                                try {
                                    var parsed = JSON.parse(content);
                                    if (parsed && typeof parsed === "object") {
                                        if (parsed.body !== undefined) content = parsed.body;
                                        if (parsed.reply) replyData = parsed.reply;
                                        if (parsed.mentions) mentionsData = parsed.mentions;
                                    }
                                } catch(e) {}
                                messageModel.append({
                                    "msgId": msg.msgId || "",
                                    "content": content,
                                    "rawContent": msg.content || "",
                                    "isMe": String(msg.senderId) === String(myUserId),
                                    "sending": false,
                                    "failed": false,
                                    "time": msg.createdAt || "",
                                    "edited": false,
                                    "read": false,
                                    "reply": replyData,
                                    "mentions": mentionsData,
                                    "senderId": msg.senderId || "",
                                    "senderName": msg.senderName || ""
                                });
                            });
                        }
                        console.log("📥 [最终历史] 加载完成, 总条数:", messageModel.count);
                        if (more && window._isLoadingHistory) window._isLoadingHistory = false;
                    } catch(e) {
                        console.error("🌐 [服务器历史] 解析响应失败:", e);
                    }
                } else {
                    console.error("🌐 [服务器历史] 请求失败, 状态码:", xhr.status, "响应:", xhr.responseText);
                }
            }
        };
        xhr.send();
    }

    // 切换置顶状态
    function togglePin(convId, pinned) {
        var xhr = new XMLHttpRequest();
        xhr.open("PATCH", window.serverUrl + "/api/conversations/" + convId);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                loadFriends();
            }
        };
        xhr.send(JSON.stringify({ "pinned": !pinned }));
    }

    // 切换静音状态
    function toggleMute(convId, muted) {
        var xhr = new XMLHttpRequest();
        xhr.open("PATCH", window.serverUrl + "/api/conversations/" + convId);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                loadFriends();
            }
        };
        xhr.send(JSON.stringify({ "muted": !muted }));
    }

    // 搜索用户、群组、消息
    function search(query, callback) {
        if (!query || query.trim() === "") {
            if (callback) callback({ users: [], groups: [], messages: [] });
            return;
        }
        var q = encodeURIComponent(query.trim());
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/search?type=USER&q=" + q);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                var result = { users: unwrapResponse(xhr.responseText) || [], groups: [], messages: [] };
                var xhr2 = new XMLHttpRequest();
                xhr2.open("GET", window.serverUrl + "/api/search?type=GROUP&q=" + q);
                xhr2.setRequestHeader("Authorization", "Bearer " + window.myToken);
                xhr2.onreadystatechange = function() {
                    if (xhr2.readyState === XMLHttpRequest.DONE && xhr2.status === 200) {
                        result.groups = unwrapResponse(xhr2.responseText) || [];
                        var xhr3 = new XMLHttpRequest();
                        xhr3.open("GET", window.serverUrl + "/api/search?type=MESSAGE&q=" + q);
                        xhr3.setRequestHeader("Authorization", "Bearer " + window.myToken);
                        xhr3.onreadystatechange = function() {
                            if (xhr3.readyState === XMLHttpRequest.DONE && xhr3.status === 200) {
                                result.messages = unwrapResponse(xhr3.responseText) || [];
                                if (callback) callback(result);
                            }
                        };
                        xhr3.send();
                    }
                };
                xhr2.send();
            }
        };
        xhr.send();
    }

    // 标记会话已读
    function markAsRead(conversationId) {
        var xhr = new XMLHttpRequest();
        xhr.open("PATCH", window.serverUrl + "/api/conversations/" + conversationId);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                console.log("✅ 已标记已读");
                loadContacts();
            }
        };
        xhr.send(JSON.stringify({ "unread": 0 }));
    }

    // 创建群组 (新 API: /api/groups/create)
    function createGroup(name, memberIds, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/groups/create");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var group = unwrapResponse(xhr.responseText);
                        loadContacts(); // 刷新列表
                        if(callback) callback(group);
                    } catch(e) {
                        if(callback) callback({ error: "解析响应失败" });
                    }
                } else {
                    var errorMsg = "创建群组失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "name": name, "memberIds": memberIds }));
    }

    // 加入群组 (新 API: /api/groups/join)
    function joinGroup(groupId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/groups/join");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    loadContacts(); // 刷新列表
                    if(callback) callback({ success: true });
                } else {
                    if(callback) callback({ error: "加入群组失败" });
                }
            }
        };
        xhr.send(JSON.stringify({ "groupId": groupId }));
    }

    // 搜索并加入群组 (通过群邀请码)
    function searchAndJoinGroup(groupCode, callback) {
        console.log("🔍 [加入群组] 开始搜索, groupCode:", groupCode);
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/groups/join");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                console.log("🔍 [加入群组] 请求完成, 状态码:", xhr.status);
                if (xhr.status === 200) {
                    try {
                        var result = unwrapResponse(xhr.responseText);
                        loadContacts(); // 刷新列表
                        if(callback) callback(result);
                    } catch(e) {
                        if(callback) callback({ error: "解析响应失败" });
                    }
                } else {
                    var errorMsg = "加入群组失败, 状态码: " + xhr.status;
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "groupCode": groupCode }));
    }

    // 退出群组 (新 API: /api/groups/leave)
    function leaveGroup(groupId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/groups/leave");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    loadContacts(); // 刷新列表
                    try {
                        if(callback) callback(unwrapResponse(xhr.responseText));
                    } catch(e) {
                        if(callback) callback({ error: "解析响应失败" });
                    }
                } else {
                    var errorMsg = "退出群组失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "groupId": groupId }));
    }

    // 解散群组
    function destroyGroup(groupId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("DELETE", window.serverUrl + "/api/groups/" + groupId);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    loadContacts(); // 刷新列表
                    try {
                        if(callback) callback(unwrapResponse(xhr.responseText));
                    } catch(e) {
                        if(callback) callback({ error: "解析响应失败" });
                    }
                } else {
                    var errorMsg = "解散群组失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "groupId": groupId }));
    }

    // 踢人 (新 API: /api/groups/kick)
    function kickFromGroup(groupId, targetUserId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("POST", window.serverUrl + "/api/groups/kick");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    loadContacts(); // 刷新列表
                    if(callback) callback({ success: true });
                } else {
                    var errorMsg = "踢人失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "groupId": groupId, "targetUserId": targetUserId }));
    }

    // 获取群成员列表 (新 API: /api/groups/:groupId/members)
    function getGroupMembers(groupId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/groups/" + groupId + "/members");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var members = unwrapResponse(xhr.responseText);
                        // 转换数据格式：将 role 转换为 isAdmin
                        var convertedMembers = [];
                        for (var i = 0; i < members.length; i++) {
                            convertedMembers.push({
                                userId: members[i].userId,
                                userName: members[i].userName,
                                avatar: members[i].avatar || "",
                                bio: members[i].bio || "",
                                isAdmin: members[i].role === "OWNER" || members[i].role === "ADMIN"
                            });
                        }
                        if(callback) callback({ members: convertedMembers, success: true });
                    } catch(e) {
                        if(callback) callback({ error: "解析群成员失败" });
                    }
                } else {
                    var errorMsg = "获取群成员失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send();
    }

    // 获取群组详细信息 (新 API: /api/groups/:groupId)
    function getGroupInfo(groupId, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/groups/" + groupId);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var groupInfo = unwrapResponse(xhr.responseText);
                        if(callback) callback(groupInfo);
                    } catch(e) {
                        if(callback) callback({ error: "解析群组信息失败" });
                    }
                } else {
                    var errorMsg = "获取群组信息失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send();
    }

    // 更新群公告 (新 API: PATCH /api/groups/:groupId/announcement)
    function updateGroupAnnouncement(groupId, announcement, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("PATCH", window.serverUrl + "/api/groups/" + groupId + "/announcement");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        if(callback) callback(unwrapResponse(xhr.responseText));
                    } catch(e) {
                        if(callback) callback({ error: "解析响应失败" });
                    }
                } else {
                    var errorMsg = "更新群公告失败";
                    try {
                        var errResp = JSON.parse(xhr.responseText);
                        if (errResp.error && errResp.error.message) errorMsg = errResp.error.message;
                    } catch(e) {}
                    if(callback) callback({ error: errorMsg });
                }
            }
        };
        xhr.send(JSON.stringify({ "announcement": announcement }));
    }

    // 更新用户资料 (PATCH /api/auth/profile)
    // AppFunctions.qml
    function updateProfile(data, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("PATCH", window.serverUrl + "/api/auth/profile");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var res = unwrapResponse(xhr.responseText);
                        console.log("📝 [更新资料] 成功拿到响应:", JSON.stringify(res));
                        // 👈 必须传两个参数：success=true, result=解析后的对象
                        callback(true, res);
                    } catch(e) {
                        console.log("❌ 解析响应失败:", e);
                        callback(false, null);
                    }
                } else {
                    console.log("❌ 更新请求失败，状态码:", xhr.status);
                    callback(false, null);
                }
            }
        };
        xhr.send(JSON.stringify(data));
    }
    // 兼容旧的 handleRegister 函数
    function handleRegister(username, password, callback) {
        console.log("📡 准备发送注册申请到:", window.serverUrl);

        register(username, password, function(userData) {
            if (userData.error) {
                console.error("❌ 注册失败:", userData.error);
                if (callback) callback(userData.error);
            } else {
                console.log("✅ 注册成功，收到数据 ID:", userData.id);
                // 注册接口不返回 token，需要自动登录一次
                login(username, password, function(loginData) {
                    if (loginData.error) {
                        console.error("❌ 注册后自动登录失败:", loginData.error);
                        if (callback) callback(loginData.error);
                    } else {
                        console.log("✅ 自动登录成功");
                        if (callback) callback(null);
                        window.handleLoginDone(loginData, window.serverUrl);
                    }
                });
            }
        });
    }
}
