import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtMultimedia
import QtCore

Page {
    id: chatPage
    property string chatName: ""
    property var modelData: null
    property string chatType: "PRIVATE"
    property string chatId: ""
    property var pendingImages: []
    property var pendingFiles: []
    property string pendingVideo: ""
    property string _editingMsgId: ""
    property var _groupMembers: []
    property var _filteredMembers: []
    property bool _showMentionPopup: false
    property int _mentionCursorPos: -1
    signal sendMessage(string text)
    signal openGroupManage()
    signal forwardMessage(string text)

    Menu {
        id: msgContextMenu
        property string content: ""
        property string msgId: ""
        property string senderName: ""
        property bool isMe: false
        MenuItem {
            text: "复制"
            onTriggered: {
                if (msgContextMenu.content) {
                    msgContextMenu.parent.copyText(msgContextMenu.content);
                }
            }
        }
        MenuItem {
            text: "回复"
            onTriggered: {
                func.setReplyTo(msgContextMenu.msgId, msgContextMenu.senderName, msgContextMenu.content);
                inputField.forceActiveFocus();
            }
        }
        MenuItem {
            text: "转发"
            onTriggered: {
                chatPage.forwardMessage(msgContextMenu.content);
            }
        }
        MenuSeparator { visible: msgContextMenu.isMe }
        MenuItem {
            visible: msgContextMenu.isMe
            text: "编辑"
            onTriggered: {
                chatPage._editingMsgId = msgContextMenu.msgId;
                inputField.text = msgContextMenu.content;
                inputField.forceActiveFocus();
            }
        }
        MenuItem {
            visible: msgContextMenu.isMe
            text: "撤回"
            onTriggered: {
                var xhr = new XMLHttpRequest();
                xhr.open("POST", window.serverUrl + "/api/messages/" + msgContextMenu.msgId + "/revoke");
                xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
                xhr.send();
            }
        }
        MenuItem {
            visible: msgContextMenu.msgId !== ""
            text: "删除"
            onTriggered: {
                var xhr = new XMLHttpRequest();
                xhr.open("DELETE", window.serverUrl + "/api/messages/" + msgContextMenu.msgId);
                xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
                xhr.send();
            }
        }
    }

    function copyText(text) {
        // Qt 无内置剪贴板访问，使用临时 TextField
        clipboardHelper.text = text;
        clipboardHelper.selectAll();
        clipboardHelper.copy();
    }

    TextField {
        id: clipboardHelper
        visible: false
        onTextChanged: selectAll()
    }

    Dialog {
        id: forwardDialog
        property string forwardContent: ""
        anchors.centerIn: parent
        width: 350; height: 450
        modal: true
        title: "转发到..."
        background: Rectangle { color: window.surfaceColor; radius: 10; border.color: window.primaryColor }
        contentItem: ColumnLayout {
            spacing: 10
            ListView {
                id: forwardList
                Layout.fillWidth: true; Layout.fillHeight: true
                model: contactModel
                clip: true
                delegate: Rectangle {
                    width: forwardList.width; height: 60
                    color: window.surfaceColor
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10
                        Rectangle {
                            width: 36; height: 36; radius: 18
                            color: model.type === "GROUP" ? window.primaryColor : window.surfaceVariantColor
                            Text { text: model.type === "GROUP" ? "👥" : (model.name[0] || "?"); anchors.centerIn: parent; color: window.textColor }
                        }
                        ColumnLayout {
                            Label { text: model.name || ""; font.bold: true; color: window.textColor }
                            Label { text: (model.lastMsgContent || "").substring(0, 30); font.pixelSize: 11; color: window.textSecondaryColor; elide: Text.ElideRight }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            var convId = model.convId || model.id;
                            var xhr = new XMLHttpRequest();
                            xhr.open("POST", window.serverUrl + "/api/messages");
                            xhr.setRequestHeader("Content-Type", "application/json");
                            xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
                            xhr.onreadystatechange = function() {
                                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                                    forwardDialog.close();
                                }
                            };
                            xhr.send(JSON.stringify({
                                "conversationId": convId,
                                "content": forwardDialog.forwardContent,
                                "messageType": "TEXT"
                            }));
                        }
                    }
                }
            }
            Button {
                Layout.alignment: Qt.AlignRight
                text: "取消"
                onClicked: forwardDialog.close()
            }
        }
    }

    FileDialog {
        id: imageDialog
        title: "选择图片"
        nameFilters: ["图片文件 (*.png *.jpg *.jpeg *.gif)", "所有文件 (*)"]
        onAccepted: {
            var paths = []
            for (var i = 0; i < selectedFiles.length; i++) paths.push(selectedFiles[i].toString())
            pendingImages = paths
        }
    }

    FileDialog {
        id: videoDialog
        title: "选择视频"
        nameFilters: ["视频文件 (*.mp4 *.mov *.avi)", "所有文件 (*)"]
        onAccepted: { pendingVideo = selectedFiles[0].toString() }
    }

    FileDialog {
        id: fileDialog
        title: "选择文件"
        nameFilters: ["所有文件 (*)"]
        onAccepted: {
            var paths = []
            for (var i = 0; i < selectedFiles.length; i++) paths.push(selectedFiles[i].toString())
            pendingFiles = paths
        }
    }

    FileDialog {
        id: saveFileDialog
        title: "保存视频到"
        fileMode: FileDialog.SaveFile
        nameFilters: ["所有文件 (*)"]
        onAccepted: {
            var savePath = selectedFile.toString();
            if (savePath.indexOf("file://") === 0) savePath = savePath.substring(7);
            var url = videoPlayer.source;
            console.log("💾 [保存] 下载:", url, "->", savePath);
            fileDownloader.download(url, savePath);
        }
    }

    FileDialog {
        id: saveImageDialog
        title: "保存图片到"
        fileMode: FileDialog.SaveFile
        nameFilters: ["图片文件 (*.png *.jpg *.jpeg *.gif *.webp)", "所有文件 (*)"]
        onAccepted: {
            var savePath = selectedFile.toString();
            if (savePath.indexOf("file://") === 0) savePath = savePath.substring(7);
            var url = imageViewer.source;
            console.log("💾 [保存] 下载:", url, "->", savePath);
            fileDownloader.download(url, savePath);
        }
    }

    // 文件右键菜单
    Menu {
        id: fileContextMenu
        property string url: ""
        property string fileName: ""
        property string msgId: ""
        property bool isMe: false
        property string _pendingOpenPath: ""
        MenuItem {
            text: "另存为"
            onTriggered: {
                saveFileGenericDialog.title = "保存 " + fileContextMenu.fileName
                saveFileGenericDialog._targetUrl = fileContextMenu.url
                var dir = StandardPaths.writableLocation(StandardPaths.DownloadLocation)
                saveFileGenericDialog.currentFile = dir + "/" + fileContextMenu.fileName
                saveFileGenericDialog.open()
            }
        }
        MenuItem {
            text: "打开"
            visible: fileContextMenu.url.indexOf("/uploads/") === 0
            onTriggered: {
                var url = fileContextMenu.url
                if (url.indexOf("/") === 0) url = window.serverUrl + url
                var dir = StandardPaths.writableLocation(StandardPaths.DownloadLocation)
                var savePath = dir + "/" + fileContextMenu.fileName
                fileContextMenu._pendingOpenPath = savePath
                console.log("📂 [打开文件] 下载:", url, "->", savePath)
                fileDownloader.download(url, savePath)
            }
        }
        MenuSeparator { visible: fileContextMenu.isMe }
        MenuItem {
            visible: fileContextMenu.isMe
            text: "撤回"
            onTriggered: {
                var xhr = new XMLHttpRequest();
                xhr.open("POST", window.serverUrl + "/api/messages/" + fileContextMenu.msgId + "/revoke");
                xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
                xhr.send();
            }
        }
        MenuItem {
            visible: fileContextMenu.msgId !== ""
            text: "删除"
            onTriggered: {
                var xhr = new XMLHttpRequest();
                xhr.open("DELETE", window.serverUrl + "/api/messages/" + fileContextMenu.msgId);
                xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
                xhr.send();
            }
        }
    }

    FileDialog {
        id: saveFileGenericDialog
        title: "保存文件到"
        fileMode: FileDialog.SaveFile
        nameFilters: ["所有文件 (*)"]
        property string _targetUrl: ""
        onAccepted: {
            var savePath = selectedFile.toString();
            if (savePath.indexOf("file://") === 0) savePath = savePath.substring(7);
            var url = _targetUrl;
            if (url.indexOf("/") === 0) url = window.serverUrl + url;
            console.log("💾 [保存] 下载:", url, "->", savePath);
            fileDownloader.download(url, savePath);
        }
    }

    Connections {
        target: fileDownloader
        function onDownloadSuccess(filePath) {
            if (fileContextMenu._pendingOpenPath !== "" && filePath === fileContextMenu._pendingOpenPath) {
                console.log("📂 [打开文件] 下载完成, 打开文件夹:", filePath)
                fileContextMenu._pendingOpenPath = ""
                var folder = filePath.substring(0, filePath.lastIndexOf("/"))
                Qt.openUrlExternally("file://" + folder)
            }
        }
        function onDownloadFailed(error) {
            if (fileContextMenu._pendingOpenPath !== "") {
                console.error("📂 [打开文件] 下载失败:", error)
                fileContextMenu._pendingOpenPath = ""
            }
        }
    }

    function uploadFile(localPath, callback) {
        var filePath = localPath
        if (filePath.startsWith("file:///")) filePath = filePath.substring(7)
        var fileName = filePath.split("/").pop() || "file"

        // 直接把路径发给服务器，服务器端读取文件
        var xhr = new XMLHttpRequest()
        xhr.open("POST", window.serverUrl + "/api/upload")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var resp = JSON.parse(xhr.responseText)
                        console.log("📎 上传成功:", resp.url)
                        callback(resp.url || "")
                    } catch(e) {
                        console.log("❌ 上传响应解析失败:", e)
                        callback("")
                    }
                } else {
                    console.log("❌ 上传失败:", xhr.status, xhr.responseText)
                    callback("")
                }
            }
        }
        xhr.send(JSON.stringify({ "path": filePath, "name": fileName }))
    }

    // 上传队列：逐条处理，防止并发导致信号连接泄露
    property var _uploadQueue: []
    property var _uploadText: ""
    property var _uploadUrls: []
    property var _uploadMimes: []
    property var _uploadNames: []
    property int _uploadPending: 0
    property bool _uploadConnected: false

    function _connectUploadSignals() {
        if (_uploadConnected) return
        fileUploader.uploadSuccess.connect(_onUploadSuccess)
        fileUploader.uploadFailed.connect(_onUploadFailed)
        _uploadConnected = true
    }

    function _disconnectUploadSignals() {
        if (!_uploadConnected) return
        fileUploader.uploadSuccess.disconnect(_onUploadSuccess)
        fileUploader.uploadFailed.disconnect(_onUploadFailed)
        _uploadConnected = false
    }

    function _onUploadSuccess(url, mime, name) {
        _uploadUrls.push(url)
        _uploadMimes.push(mime || "")
        _uploadNames.push(name || "")
        _uploadPending--
        if (_uploadPending <= 0) {
            var msg = { "body": _uploadText, "files": _uploadUrls, "mimes": _uploadMimes, "names": _uploadNames }
            chatPage.sendMessage(JSON.stringify(msg))
            inputField.text = ""
            pendingImages = []
            pendingFiles = []
            pendingVideo = ""
            _processUploadQueue()
        }
    }

    function _onUploadFailed(error) {
        console.log("❌ 上传失败:", error)
        _uploadPending--
        if (_uploadPending <= 0) {
            var msg = { "body": _uploadText, "files": _uploadUrls, "mimes": _uploadMimes, "names": _uploadNames }
            chatPage.sendMessage(JSON.stringify(msg))
            inputField.text = ""
            pendingImages = []
            pendingFiles = []
            pendingVideo = ""
            _processUploadQueue()
        }
    }

    function _processUploadQueue() {
        if (_uploadQueue.length === 0) {
            _disconnectUploadSignals()
            return
        }
        _connectUploadSignals()
        var entry = _uploadQueue.shift()
        _uploadText = entry.text
        _uploadUrls = []
        _uploadMimes = []
        _uploadNames = []
        _uploadPending = entry.images.length + entry.files.length + (entry.video !== "" ? 1 : 0)
        for (var i = 0; i < entry.images.length; i++)
            fileUploader.upload(entry.images[i], window.serverUrl, window.myToken)
        for (var j = 0; j < entry.files.length; j++)
            fileUploader.upload(entry.files[j], window.serverUrl, window.myToken)
        if (entry.video !== "")
            fileUploader.upload(entry.video, window.serverUrl, window.myToken)
    }

    function _loadGroupMembers() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/groups/" + chatId + "/members");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var resp = JSON.parse(xhr.responseText);
                    chatPage._groupMembers = (resp.success ? resp.data || [] : resp) || [];
                } catch(e) {}
            }
        };
        xhr.send();
    }

    function doSend() {
        chatPage._showMentionPopup = false
        var text = inputField.text.trim()
        if (text === "" && pendingImages.length === 0 && pendingVideo === "" && pendingFiles.length === 0) return

        // 编辑模式
        if (chatPage._editingMsgId !== "") {
            var xhr = new XMLHttpRequest();
            xhr.open("POST", window.serverUrl + "/api/messages/" + chatPage._editingMsgId + "/edit");
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE) {
                    if (xhr.status === 200) {
                        console.log("✏️ 消息已编辑:", chatPage._editingMsgId);
                    } else {
                        console.log("❌ 编辑失败:", xhr.status, xhr.responseText);
                    }
                }
            };
            xhr.send(JSON.stringify({ "content": text }));
            chatPage._editingMsgId = "";
            inputField.text = "";
            return;
        }

        if (pendingImages.length === 0 && pendingFiles.length === 0 && pendingVideo === "") {
            chatPage.sendMessage(text)
            inputField.text = ""
            return
        }

        _uploadQueue.push({
            "text": text,
            "images": pendingImages.slice(),
            "files": pendingFiles.slice(),
            "video": pendingVideo
        })
        if (_uploadQueue.length === 1)
            _processUploadQueue()
    }

    background: Rectangle { color: window.bgColor }

    header: Rectangle {
        height: 50; color: window.primaryColor
        Button {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            visible: window.isMobile; text: "◀"; flat: true
            onClicked: mobileStack.pop()
        }
        Button {
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: chatPage.chatType === "GROUP"
            text: "⚙️"; flat: true
            contentItem: Text { text: parent.text; color: window.surfaceColor; font.pixelSize: 18 }
            background: Rectangle { radius: 18; color: parent.pressed ? window.primaryDarkColor : window.primaryColor }
            onClicked: chatPage.openGroupManage()
        }
        Rectangle { width: parent.width; height: 1; color: window.dividerColor; anchors.bottom: parent.bottom; opacity: 0.5 }
        Label { text: chatPage.chatName; anchors.centerIn: parent; font.bold: true; font.pixelSize: 16; color: window.surfaceColor }
    }

    Rectangle {
        width: parent.width
        height: 30
        visible: window._isLoadingHistory
        z: 2
        color: "transparent"
        BusyIndicator { anchors.centerIn: parent; running: parent.visible; height: 20; width: 20 }
    }

    ListView {
        id: msgList
        anchors.fill: parent; anchors.margins: 15
        model: chatPage.modelData; spacing: 15; clip: true
        property bool _preventAutoScroll: false
        onCountChanged: {
            if (!_preventAutoScroll && !window._isLoadingHistory) Qt.callLater(msgList.positionViewAtEnd)
        }
        property real prevY: 0
        onContentYChanged: {
            if (contentY <= 0 && prevY > 0 && window._hasMoreHistory && !window._isLoadingHistory) {
                _preventAutoScroll = true;
                func.loadMoreMessages();
                _preventAutoScroll = false;
            }
            prevY = contentY;
        }
        delegate: RowLayout {
            width: msgList.width
            layoutDirection: model.isMe ? Qt.RightToLeft : Qt.LeftToRight
            spacing: 10
            Column {
                visible: !model.isMe; Layout.alignment: Qt.AlignTop
                spacing: 2
            Rectangle {
                width: 40; height: 40; radius: 20
                color: window.textSecondaryColor
                anchors.horizontalCenter: parent.horizontalCenter
                Text { text: (model.senderName || chatPage.chatName)[0] || "?"; anchors.centerIn: parent; color: window.surfaceColor; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var uid = model.senderId || "";
                        if (uid !== "" && uid !== window.myUserId)
                            userCard.open(uid);
                    }
                }
            }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: model.senderName || ""
                    color: window.subtitleColor; font.pixelSize: 9
                    visible: chatPage.chatType === "GROUP" && text !== ""
                    elide: Text.ElideRight; maximumLineCount: 1
                    width: 40
                }
            }

            // 系统消息
            Label {
                visible: model.type === "system"
                text: model.content
                anchors.horizontalCenter: parent.horizontalCenter
                color: window.subtitleColor
                font.pixelSize: 12; font.italic: true
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                Layout.topMargin: 8; Layout.bottomMargin: 8
            }

            // 纯文本气泡
            Column {
                visible: model.type !== "system" && (function() {
                    try { var p = JSON.parse(model.content.replace(/[\r\n]+/g, "")); return !(p && p.files); } catch(e) {}
                    return true;
                })()
                spacing: 2
                Layout.maximumWidth: msgList.width * 0.7

                // 回复预览
                Rectangle {
                    visible: model.reply !== undefined && model.reply !== null
                    width: parent.width; height: replyCol.implicitHeight + 12; radius: 8
                    color: model.isMe ? Qt.rgba(1,1,1,0.15) : window.surfaceVariantColor
                    border.color: window.dividerColor; border.width: 1
                    ColumnLayout {
                        id: replyCol; anchors.fill: parent; anchors.margins: 6; spacing: 1
                        Text {
                            text: model.reply && model.reply.senderName ? model.reply.senderName : ""
                            color: window.primaryColor; font.pixelSize: 11; font.bold: true
                            visible: text !== ""
                        }
                        Text {
                            Layout.fillWidth: true
                            text: model.reply && model.reply.preview ? model.reply.preview : ""
                            color: window.textSecondaryColor; font.pixelSize: 11
                            elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
                            visible: text !== ""
                        }
                    }
                }

                Rectangle {
                    color: model.isMe ? window.bubbleMeColor : window.surfaceColor; radius: 12
                    border.width: model.isMe ? 0 : 1; border.color: window.dividerColor
                    width: Math.min(Math.max(msgText.implicitWidth + 24 + (model.edited ? 50 : 0), replyCol.width || 0), msgList.width * 0.7)
                    implicitHeight: msgText.implicitHeight + 20 + (model.isMe && (model.sending || model.failed) ? 18 : 0)
                RowLayout {
                    anchors.fill: parent; anchors.margins: 12
                    spacing: 4
                    Text { id: msgText; text: model.mentions && model.mentions.length > 0 ? displayText : model.content; Layout.fillWidth: true
                        color: model.isMe ? "white" : window.textColor; font.pixelSize: 14; wrapMode: Text.Wrap; lineHeight: 1.2
                        textFormat: model.mentions && model.mentions.length > 0 ? Text.RichText : Text.PlainText
                        property string displayText: {
                            var t = (model.content || "").replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
                            if (!model.mentions || model.mentions.length === 0) return t;
                            for (var i = 0; i < model.mentions.length; i++) {
                                var name = model.mentions[i].name || model.mentions[i];
                                var escapedName = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
                                t = t.replace(new RegExp("@" + escapedName, "g"),
                                    "<span style='color:" + window.primaryColor + ";font-weight:bold'>@" + name.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;') + "</span>");
                            }
                            return t;
                        }
                    }
                    Text {
                        visible: model.edited === true
                        text: "(已编辑)"
                        color: model.isMe ? Qt.rgba(1,1,1,0.6) : window.subtitleColor
                        font.pixelSize: 11; font.italic: true
                        Layout.alignment: Qt.AlignBottom
                    }
                }
                Text {
                    visible: model.isMe && model.sending
                    text: "发送中..."
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: model.isMe ? Qt.rgba(1,1,1,0.6) : window.subtitleColor
                    font.pixelSize: 10
                }
                Text {
                    visible: model.isMe && model.read
                    text: "✓✓ 已读"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.right: parent.right; anchors.rightMargin: 10
                    color: Qt.rgba(1,1,1,0.5); font.pixelSize: 10
                }
                Text {
                    visible: model.isMe && model.failed
                    text: "发送失败 点击重试"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#ff6b6b"
                    font.pixelSize: 10
                }
                MouseArea {
                    visible: model.isMe && model.failed
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var idx = index;
                        var content = model.content;
                        func.retryMessage(idx, content);
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onPressAndHold: (mouse) => {
                        if (mouse.button === Qt.RightButton || mouse.source === Qt.MouseEventNotSynthesized) {
                            msgContextMenu.content = model.content;
                            msgContextMenu.msgId = model.msgId;
                            msgContextMenu.senderName = chatPage.chatName;
                            msgContextMenu.isMe = model.isMe;
                            msgContextMenu.popup();
                        }
                    }
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            msgContextMenu.content = model.content;
                            msgContextMenu.msgId = model.msgId;
                            msgContextMenu.senderName = chatPage.chatName;
                            msgContextMenu.isMe = model.isMe;
                            msgContextMenu.popup();
                        }
                    }
                }
                }
            }

            // 文件/图片气泡
            // 统一解析函数（处理换行）
            function parseFileContent(content) {
                try { return JSON.parse(content.replace(/[\r\n]+/g, "")); } catch(e) {}
                return null;
            }

            Rectangle {
                visible: {
                    var p = parseFileContent(model.content);
                    return !!(p && p.files);
                }
                color: model.isMe ? window.bubbleMeColor : window.surfaceColor; radius: 12
                border.width: model.isMe ? 0 : 1; border.color: window.dividerColor
                width: Math.min(msgList.width * 0.6, 300)
                height: fileBubbleCol.implicitHeight + 20

                // 回复预览（文件气泡上方）
                Rectangle {
                    visible: model.reply !== undefined && model.reply !== null
                    anchors.bottom: parent.top; anchors.bottomMargin: 4
                    anchors.left: parent.left; anchors.right: parent.right
                    height: fileReplyCol.implicitHeight + 12; radius: 8
                    color: model.isMe ? Qt.rgba(1,1,1,0.15) : window.surfaceVariantColor
                    border.color: window.dividerColor; border.width: 1
                    ColumnLayout {
                        id: fileReplyCol; anchors.fill: parent; anchors.margins: 6; spacing: 1
                        Text {
                            text: model.reply && model.reply.senderName ? model.reply.senderName : ""
                            color: window.primaryColor; font.pixelSize: 11; font.bold: true
                            visible: text !== ""
                        }
                        Text {
                            Layout.fillWidth: true
                            text: model.reply && model.reply.preview ? model.reply.preview : ""
                            color: window.textSecondaryColor; font.pixelSize: 11
                            elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
                            visible: text !== ""
                        }
                    }
                }

                // 解析函数
                function getFileUrl() {
                    var p = parseFileContent(model.content);
                    if (p && p.files && p.files.length > 0) {
                        var url = p.files[0];
                        if (url.indexOf("/") === 0) url = window.serverUrl + url;
                        return url;
                    }
                    return "";
                }
                function isImageFile() {
                    var p = parseFileContent(model.content);
                    if (p && p.files && p.files.length > 0 && p.mimes && p.mimes.length > 0)
                        return (p.mimes[0] || "").indexOf("image/") === 0;
                    return false;
                }
                function isVideoFile() {
                    var p = parseFileContent(model.content);
                    if (p && p.files && p.files.length > 0 && p.mimes && p.mimes.length > 0)
                        return (p.mimes[0] || "").indexOf("video/") === 0;
                    return false;
                }
                function getFileName() {
                    var p = parseFileContent(model.content);
                    if (p && p.names && p.names.length > 0 && p.names[0])
                        return p.names[0];
                    if (p && p.files && p.files.length > 0)
                        return p.files[0].split("/").pop();
                    return "文件";
                }
                function getBody() {
                    var p = parseFileContent(model.content);
                    return (p && p.body) || "";
                }

                Column {
                    id: fileBubbleCol
                    anchors.centerIn: parent
                    width: parent.width - 20
                    spacing: 6

                    // 图片缩略图（仅 MIME 为 image/* 时加载）
                    Rectangle {
                        width: 120; height: 90
                        visible: fileBubbleCol.parent.isImageFile()
                        radius: 8; clip: true
                        color: Qt.rgba(0,0,0,0.05)
                        Loader {
                            anchors.fill: parent
                            active: fileBubbleCol.parent.isImageFile()
                            sourceComponent: Image {
                                source: fileBubbleCol.parent.getFileUrl()
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    fileContextMenu.url = fileBubbleCol.parent.getFileUrl()
                                    fileContextMenu.fileName = fileBubbleCol.parent.getFileName()
                                    fileContextMenu.msgId = model.msgId
                                    fileContextMenu.isMe = model.isMe
                                    fileContextMenu.popup()
                                } else {
                                    imageViewer.source = fileBubbleCol.parent.getFileUrl();
                                    var p = parseFileContent(model.content);
                                    imageViewer.mime = (p && p.mimes && p.mimes[0]) || "";
                                    imageViewer.fileName = (p && p.names && p.names[0]) || "image.png";
                                    imageViewer.visible = true;
                                }
                            }
                        }
                    }

                    // 视频缩略图（播放按钮）
                    Rectangle {
                        width: 120; height: 90
                        visible: fileBubbleCol.parent.isVideoFile()
                        radius: 8; clip: true
                        color: Qt.rgba(0,0,0,0.15)
                        Text {
                            text: "▶"
                            anchors.centerIn: parent
                            font.pixelSize: 32; color: "white"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    fileContextMenu.url = fileBubbleCol.parent.getFileUrl()
                                    fileContextMenu.fileName = fileBubbleCol.parent.getFileName()
                                    fileContextMenu.msgId = model.msgId
                                    fileContextMenu.isMe = model.isMe
                                    fileContextMenu.popup()
                                } else {
                                    videoPlayer.source = fileBubbleCol.parent.getFileUrl();
                                    var p = parseFileContent(model.content);
                                    videoPlayer.mime = (p && p.mimes && p.mimes[0]) || "";
                                    videoPlayer.fileName = (p && p.names && p.names[0]) || "video.mp4";
                                    videoPlayer.visible = true;
                                }
                            }
                        }
                    }

                    // 文件名（可点击打开）
                    Text {
                        width: parent.width
                        visible: !fileBubbleCol.parent.isImageFile()
                        text: "📎 " + fileBubbleCol.parent.getFileName()
                        color: model.isMe ? "white" : window.textColor
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    fileContextMenu.url = fileBubbleCol.parent.getFileUrl()
                                    fileContextMenu.fileName = fileBubbleCol.parent.getFileName()
                                    fileContextMenu.msgId = model.msgId
                                    fileContextMenu.isMe = model.isMe
                                    fileContextMenu.popup()
                                } else {
                                    var url = fileBubbleCol.parent.getFileUrl()
                                    var fileName = fileBubbleCol.parent.getFileName()
                                    var dir = StandardPaths.writableLocation(StandardPaths.DownloadLocation)
                                    var savePath = dir + "/" + fileName
                                    fileContextMenu._pendingOpenPath = savePath
                                    console.log("📂 [打开文件] 下载:", url, "->", savePath)
                                    fileDownloader.download(url, savePath)
                                }
                            }
                        }
                    }

                    // 文字内容
                    Text {
                        width: parent.width
                        visible: fileBubbleCol.parent.getBody().length > 0
                        text: fileBubbleCol.parent.getBody()
                        color: model.isMe ? "white" : window.textColor
                        font.pixelSize: 14; wrapMode: Text.Wrap; lineHeight: 1.2
                    }

                    // 图片文件名
                    Text {
                        width: parent.width
                        visible: fileBubbleCol.parent.isImageFile()
                        text: fileBubbleCol.parent.getFileName()
                        color: model.isMe ? Qt.rgba(1,1,1,0.7) : window.subtitleColor
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                // 发送状态
                Text {
                    visible: model.isMe && model.sending
                    text: "发送中..."
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.right: parent.right; anchors.rightMargin: 10
                    color: Qt.rgba(1,1,1,0.6); font.pixelSize: 10
                }
                Text {
                    visible: model.isMe && model.read
                    text: "✓✓ 已读"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.right: parent.right; anchors.rightMargin: 10
                    color: Qt.rgba(1,1,1,0.5); font.pixelSize: 10
                }
                Text {
                    visible: model.isMe && model.failed
                    text: "发送失败 点击重试"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                    anchors.right: parent.right; anchors.rightMargin: 10
                    color: "#ff6b6b"; font.pixelSize: 10
                }
                MouseArea {
                    visible: model.isMe && model.failed
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: func.retryMessage(index, model.content)
                }
            }

            Item { Layout.fillWidth: true }
        }
    }

    // 滚动到底部 FAB
    property bool _showScrollDown: false

    Rectangle {
        visible: _showScrollDown
        width: 40; height: 40; radius: 20
        color: window.primaryColor
        anchors.bottom: parent.bottom; anchors.bottomMargin: 80
        anchors.horizontalCenter: parent.horizontalCenter
        z: 10
        Text {
            text: "↓"
            anchors.centerIn: parent
            color: "white"; font.pixelSize: 20; font.bold: true
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                msgList.positionViewAtEnd();
                _showScrollDown = false;
            }
        }
    }

    Connections {
        target: msgList
        function onContentYChanged() {
            if (!msgList || msgList.count === 0) return;
            var atBottom = msgList.contentY + msgList.height >= msgList.contentHeight - 50;
            _showScrollDown = !atBottom;
        }
    }

    footer: ColumnLayout {
        spacing: 0
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            color: Qt.rgba(window.primaryColor.r, window.primaryColor.g, window.primaryColor.b, 0.1)
            visible: chatPage._editingMsgId !== ""
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 15; anchors.rightMargin: 15
                spacing: 6
                Text {
                    text: "✏️ 编辑消息"
                    color: window.primaryColor; font.pixelSize: 11; font.italic: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "取消"
                    color: window.primaryColor; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; onClicked: { chatPage._editingMsgId = ""; inputField.text = "" } }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            color: window.surfaceColor
            visible: window.typingUserName !== "" && chatPage._editingMsgId === ""
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 15
                spacing: 6
                BusyIndicator {
                    width: 12; height: 12; running: parent.visible
                }
                Text {
                    text: window.typingUserName + " 正在输入..."
                    color: window.subtitleColor; font.pixelSize: 11; font.italic: true
                }
            }
        }
        Rectangle {
            visible: chatPage._showMentionPopup
            height: Math.min(chatPage._filteredMembers.length * 40, 160)
            Layout.fillWidth: true
            color: window.surfaceColor
            border.color: window.dividerColor
            ListView {
                anchors.fill: parent
                model: chatPage._filteredMembers
                clip: true
                delegate: Rectangle {
                    width: parent.width; height: 40
                    color: mouseArea.containsMouse ? window.surfaceVariantColor : "transparent"
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 15
                        anchors.verticalCenter: parent.verticalCenter
                        text: "@" + modelData.userName
                        color: window.primaryColor; font.pixelSize: 13; font.bold: true
                    }
                    MouseArea {
                        id: mouseArea; anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var text = inputField.text;
                            var before = text.substring(0, chatPage._mentionCursorPos);
                            var after = text.substring(inputField.cursorPosition);
                            inputField.text = before + "@" + modelData.userName + " " + after;
                            inputField.cursorPosition = before.length + modelData.userName.length + 2;
                            chatPage._showMentionPopup = false;
                        }
                    }
                }
            }
        }
        Rectangle {
            id: footerBar; height: 60; color: window.surfaceColor
            Layout.fillWidth: true
            Rectangle { width: parent.width; height: 1; color: window.dividerColor; anchors.top: parent.top }
            RowLayout {
                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 10; height: 60; spacing: 8

                Rectangle {
                    width: 36; height: 36; radius: 18; color: window.surfaceVariantColor
                    Text { anchors.centerIn: parent; text: "+"; color: window.primaryColor; font.pixelSize: 22; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: attachMenu.popup() }
                }
                Menu {
                    id: attachMenu
                    MenuItem { text: "📷 图片"; onTriggered: imageDialog.open() }
                    MenuItem { text: "🎬 视频"; onTriggered: videoDialog.open() }
                    MenuItem { text: "📎 文件"; onTriggered: fileDialog.open() }
                }

                TextField {
                    id: inputField; Layout.fillWidth: true
                    placeholderText: "输入消息..."; font.pixelSize: 14; color: window.textColor
                    placeholderTextColor: window.subtitleColor; verticalAlignment: TextInput.AlignVCenter
                    background: Rectangle { color: window.surfaceVariantColor; radius: 20
                        border.color: inputField.activeFocus ? window.primaryColor : "transparent"; border.width: 1 }
                    onAccepted: chatPage.doSend()
                    onTextChanged: {
                        if (inputField.text.length > 0 && socket.status === WebSocket.Open && window.currentChatId) {
                            socket.sendTextMessage(JSON.stringify({
                                event: "typing",
                                data: { targetId: window.currentChatId }
                            }))
                        }
                        if (chatPage.chatType === "GROUP") {
                            var cursorPos = inputField.cursorPosition;
                            var beforeCursor = inputField.text.substring(0, cursorPos);
                            var atIndex = beforeCursor.lastIndexOf("@");
                            if (atIndex >= 0 && (atIndex === 0 || beforeCursor[atIndex - 1] === " ")) {
                                var query = beforeCursor.substring(atIndex + 1);
                                if (query.indexOf(" ") === -1) {
                                    if (chatPage._groupMembers.length === 0) chatPage._loadGroupMembers();
                                    var filtered = [];
                                    for (var i = 0; i < chatPage._groupMembers.length; i++) {
                                        if (chatPage._groupMembers[i].userName.toLowerCase().startsWith(query.toLowerCase())) {
                                            filtered.push(chatPage._groupMembers[i]);
                                        }
                                    }
                                    chatPage._filteredMembers = filtered;
                                    chatPage._mentionCursorPos = atIndex;
                                    chatPage._showMentionPopup = filtered.length > 0;
                                    return;
                                }
                            }
                            chatPage._showMentionPopup = false;
                        }
                    }
                }
                Button {
                    id: sendButton; text: "发送"; flat: true
                    enabled: inputField.text.trim().length > 0 || chatPage.pendingImages.length > 0 || chatPage.pendingVideo !== "" || chatPage.pendingFiles.length > 0
                    contentItem: Text { text: "发送"; color: sendButton.enabled ? window.primaryColor : window.subtitleColor
                        font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    onClicked: chatPage.doSend()
                }
            }
        }
    }

    // 全屏图片预览（独立窗口）
    Window {
        id: imageViewer
        width: 800; height: 600
        visible: false
        title: "图片预览"
        color: "black"
        modality: Qt.ApplicationModal

        property string source: ""
        property string mime: ""
        property string fileName: ""

        Image {
            anchors.fill: parent
            anchors.margins: 40
            source: imageViewer.source
            fillMode: Image.PreserveAspectFit
            asynchronous: true

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: imageViewer.visible = false
            }
        }

        // 关闭按钮
        Rectangle {
            width: 36; height: 36; radius: 18
            color: Qt.rgba(1,1,1,0.15)
            anchors.top: parent.top; anchors.topMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 10
            z: 10
            Text {
                text: "✕"
                anchors.centerIn: parent
                color: "white"; font.pixelSize: 16
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: imageViewer.visible = false
            }
        }

        // 保存按钮
        Rectangle {
            width: 36; height: 36; radius: 18
            color: Qt.rgba(1,1,1,0.15)
            anchors.top: parent.top; anchors.topMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 52
            z: 10
            Text {
                text: "💾"
                anchors.centerIn: parent
                font.pixelSize: 16
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var mime = imageViewer.mime || "";
                    var ext = "png";
                    if (mime.indexOf("jpeg") >= 0 || mime.indexOf("jpg") >= 0) ext = "jpg";
                    else if (mime.indexOf("gif") >= 0) ext = "gif";
                    else if (mime.indexOf("webp") >= 0) ext = "webp";
                    else if (mime.indexOf("bmp") >= 0) ext = "bmp";
                    saveImageDialog.defaultSuffix = ext;
                    var dir = StandardPaths.writableLocation(StandardPaths.DownloadLocation);
                    saveImageDialog.currentFile = dir + "/" + (imageViewer.fileName || "image." + ext);
                    saveImageDialog.open();
                }
            }
        }

        Text {
            text: "点击图片关闭"
            anchors.bottom: parent.bottom; anchors.bottomMargin: 15
            anchors.horizontalCenter: parent.horizontalCenter
            color: "white"; opacity: 0.5; font.pixelSize: 12
        }
    }

    // 全屏视频播放器（独立窗口）
    Window {
        id: videoPlayer
        width: 800; height: 600
        visible: false
        title: "视频播放"
        color: "black"
        modality: Qt.ApplicationModal

        property string source: ""
        property string mime: ""
        property string fileName: ""

        onVisibleChanged: {
            if (!visible) video.stop();
        }

        Video {
            id: video
            anchors.fill: parent
            anchors.margins: 40
            source: videoPlayer.source
            autoPlay: true
        }

        // 点击视频区域 暂停/继续
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (video.playbackState === Video.PlayingState)
                    video.pause();
                else
                    video.play();
            }
        }

        // 关闭按钮
        Rectangle {
            width: 36; height: 36; radius: 18
            color: Qt.rgba(1,1,1,0.15)
            anchors.top: parent.top; anchors.topMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 10
            z: 10
            Text {
                text: "✕"
                anchors.centerIn: parent
                color: "white"; font.pixelSize: 16
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: videoPlayer.visible = false
            }
        }

        // 保存按钮
        Rectangle {
            width: 36; height: 36; radius: 18
            color: Qt.rgba(1,1,1,0.15)
            anchors.top: parent.top; anchors.topMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 52
            z: 10
            Text {
                text: "💾"
                anchors.centerIn: parent
                font.pixelSize: 16
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    // 从 MIME 推断后缀
                    var mime = videoPlayer.mime || "";
                    var ext = "mp4";
                    if (mime.indexOf("webm") >= 0) ext = "webm";
                    else if (mime.indexOf("ogg") >= 0) ext = "ogv";
                    else if (mime.indexOf("avi") >= 0) ext = "avi";
                    else if (mime.indexOf("mov") >= 0) ext = "mov";
                    saveFileDialog.defaultSuffix = ext;
                    var dir = StandardPaths.writableLocation(StandardPaths.DownloadLocation);
                    saveFileDialog.currentFile = dir + "/" + (videoPlayer.fileName || "video." + ext);
                    saveFileDialog.open();
                }
            }
        }

        // 进度条
        Rectangle {
            id: progressBar
            anchors.bottom: parent.bottom; anchors.bottomMargin: 10
            anchors.left: parent.left; anchors.leftMargin: 20
            anchors.right: parent.right; anchors.rightMargin: 20
            height: 6; radius: 3
            color: Qt.rgba(1,1,1,0.2)
            z: 10

            Rectangle {
                height: parent.height; radius: 3
                color: window.primaryColor
                width: video.duration > 0 ? (video.position / video.duration) * parent.width : 0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (video.duration > 0)
                        video.position = (mouseX / width) * video.duration;
                }
            }

            Text {
                anchors.bottom: parent.top; anchors.bottomMargin: 4
                anchors.left: parent.left
                color: "white"; opacity: 0.7; font.pixelSize: 11
                text: progressBar.formatTime(video.position) + " / " + progressBar.formatTime(video.duration)
            }

            function formatTime(ms) {
                var s = Math.floor(ms / 1000);
                var m = Math.floor(s / 60);
                s = s % 60;
                return m + ":" + (s < 10 ? "0" : "") + s;
            }
        }
    }
}
