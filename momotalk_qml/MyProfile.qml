import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.platform

Rectangle {
    id: root
    Layout.fillWidth: true
    Layout.fillHeight: true
    color: window.surfaceVariantColor // 页面大背景

    // 属性由外层 Sidebar 或 Main 传入
    property var window: null
    property var func: null
    property string myUserId: ""
    property string myUserName: ""
    property string myFriendCode: ""
    property string myAvatar: ""
    property string myBio: ""
    property string serverUrl: window ? window.serverUrl || "http://127.0.0.1:3000" : "http://127.0.0.1:3000"
    property bool isUploadingAvatar: false

    FileDialog {
        id: avatarFileDialog
        title: "选择头像"
        nameFilters: ["图片文件 (*.png *.jpg *.jpeg *.gif *.bmp)", "所有文件 (*)"]
        onAccepted: {
            var localPath = avatarFileDialog.selectedFile.toString()
            console.log("📸 选择头像文件:", localPath)
            root.isUploadingAvatar = true
            fileUploader.uploadSuccess.connect(onAvatarUploadSuccess)
            fileUploader.uploadFailed.connect(onAvatarUploadFailed)
            fileUploader.upload(localPath, root.serverUrl, window.myToken)
        }
    }

    function onAvatarUploadSuccess(url, mime, name) {
        fileUploader.uploadSuccess.disconnect(onAvatarUploadSuccess)
        fileUploader.uploadFailed.disconnect(onAvatarUploadFailed)
        console.log("✅ 头像上传成功:", url)
        root.isUploadingAvatar = false
        if (root.func) {
            root.func.updateProfile({avatar: url}, function(success, result) {
                if (success && result) {
                    if (result.avatar !== undefined) window.myAvatar = result.avatar
                    root.myAvatar = window.myAvatar || ""
                    console.log("✨ 头像更新成功:", root.myAvatar)
                } else {
                    console.error("❌ 头像更新失败")
                }
            })
        }
    }

    function onAvatarUploadFailed(error) {
        fileUploader.uploadSuccess.disconnect(onAvatarUploadSuccess)
        fileUploader.uploadFailed.disconnect(onAvatarUploadFailed)
        root.isUploadingAvatar = false
        console.error("❌ 头像上传失败:", error)
    }

    ScrollView {
        anchors.fill: parent
        contentWidth: parent.width
        clip: true

        ColumnLayout {
            width: parent.width
            spacing: 25

            Item { Layout.preferredHeight: 20 }

            // --- 1. 头像显示区 ---
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 130; height: 130; radius: 65; clip: true
                color: window.primaryColor
                border.color: window.surfaceColor; border.width: 4

                Item {
                    anchors.fill: parent
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        source: root.myAvatar ? (root.myAvatar.startsWith("http") ? root.myAvatar : root.serverUrl + root.myAvatar) : ""
                        visible: root.myAvatar !== ""
                    }
                    Text {
                        anchors.centerIn: parent
                        text: root.myUserName ? root.myUserName[0].toUpperCase() : "?"
                        color: window.surfaceColor
                        font.pixelSize: 48; font.bold: true
                        visible: root.myAvatar === ""
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: "#80000000"
                        visible: root.isUploadingAvatar
                        BusyIndicator {
                            anchors.centerIn: parent
                            running: root.isUploadingAvatar
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!root.isUploadingAvatar) avatarFileDialog.open()
                    }
                }

                Button {
                    anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 8
                    text: "更换头像"
                    enabled: !root.isUploadingAvatar
                    visible: !root.isUploadingAvatar
                    contentItem: Text {
                        text: parent.text; color: window.surfaceColor; font.pixelSize: 10
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 11
                        color: parent.pressed ? Qt.darker(window.primaryColor, 1.1) : window.primaryLightColor
                    }
                    onClicked: avatarFileDialog.open()
                }
            }

            // --- 2. 资料卡片 (强制浅色模式) ---
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 30; Layout.rightMargin: 30
                Layout.preferredHeight: 420
                radius: 12
                color: window.surfaceColor // 强制纯白卡片背景
                border.color: window.dividerColor; border.width: 1

                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 25; spacing: 15

                    Label {
                        text: "个人资料修改"
                        font.pixelSize: 18; font.bold: true
                        color: window.textColor // 强制深灰标题
                    }

                    // 名字输入
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 5
                        Label { text: "昵称"; font.pixelSize: 12; color: window.textSecondaryColor }
                        TextField {
                            id: nameInput
                            Layout.fillWidth: true; Layout.preferredHeight: 45
                            text: root.myUserName
                            color: window.textColor // 强制深色文字
                            placeholderText: "输入新名字..."
                            placeholderTextColor: window.subtitleColor
                            background: Rectangle {
                                radius: 8; color: window.surfaceVariantColor
                                border.color: nameInput.activeFocus ? window.primaryColor : window.dividerColor
                                border.width: nameInput.activeFocus ? 2 : 1
                            }
                        }
                    }

                    // 签名输入
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 5
                        Label { text: "个人简介"; font.pixelSize: 12; color: window.textSecondaryColor }
                        TextField {
                            id: bioInput
                            Layout.fillWidth: true; Layout.preferredHeight: 45
                            text: root.myBio
                            color: window.textColor // 强制深色文字
                            placeholderText: "用一句话介绍自己..."
                            placeholderTextColor: window.subtitleColor
                            background: Rectangle {
                                radius: 8; color: window.surfaceVariantColor
                                border.color: bioInput.activeFocus ? window.primaryColor : window.dividerColor
                            }
                        }
                    }

                    // 密码修改
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 5
                        Label { text: "当前密码 (改密码必填)"; font.pixelSize: 12; color: window.textSecondaryColor }
                        TextField {
                            id: currentPasswordInput
                            Layout.fillWidth: true; Layout.preferredHeight: 45
                            echoMode: TextInput.Password
                            color: window.textColor
                            placeholderText: "输入当前密码..."
                            placeholderTextColor: window.subtitleColor
                            background: Rectangle {
                                radius: 8; color: window.surfaceVariantColor
                                border.color: currentPasswordInput.activeFocus ? window.primaryColor : window.dividerColor
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 5
                        Label { text: "新密码 (不改请留空)"; font.pixelSize: 12; color: window.textSecondaryColor }
                        TextField {
                            id: passwordInput
                            Layout.fillWidth: true; Layout.preferredHeight: 45
                            echoMode: TextInput.Password
                            color: window.textColor
                            placeholderText: "至少8位，包含字母和数字"
                            placeholderTextColor: window.subtitleColor
                            background: Rectangle {
                                radius: 8; color: window.surfaceVariantColor
                                border.color: passwordInput.activeFocus ? window.primaryColor : window.dividerColor
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // 保存按钮组
                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        spacing: 12
                        Button {
                            text: "重置"
                            contentItem: Text { text: "重置"; color: window.textSecondaryColor; horizontalAlignment: Text.AlignHCenter }
                            background: Rectangle { radius: 8; color: window.surfaceVariantColor }
                            onClicked: {
                                nameInput.text = root.myUserName;
                                bioInput.text = root.myBio;
                                passwordInput.text = "";
                                currentPasswordInput.text = "";
                            }
                        }
                        Button {
                            id: saveBtn
                            text: "确认保存"
                            Layout.preferredWidth: 100; Layout.preferredHeight: 40
                            contentItem: Text { text: "确认保存"; color: window.surfaceColor; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            background: Rectangle { radius: 8; color: saveBtn.pressed ? Qt.darker(window.primaryColor, 1.2) : window.primaryColor }
                            // MyProfile.qml 修正后的保存逻辑
                            onClicked: {
                                var updateData = {};
                                if (nameInput.text !== root.myUserName) updateData.name = nameInput.text;
                                if (bioInput.text !== root.myBio) updateData.bio = bioInput.text;
                                if (passwordInput.text.length > 0) {
                                    updateData.password = passwordInput.text;
                                    updateData.currentPassword = currentPasswordInput.text;
                                }

                                if (Object.keys(updateData).length > 0 && root.func) {
                                    root.func.updateProfile(updateData, function(success, result) {
                                        if (success && result) {
                                            console.log("✅ 后端更新成功，开始刷新全局窗口属性");

                                            if (result.name !== undefined) window.myUserName = result.name;
                                            if (result.bio !== undefined) window.myBio = result.bio;
                                            if (result.avatar !== undefined) window.myAvatar = result.avatar;

                                            root.myUserName = window.myUserName;
                                            root.myBio = window.myBio;
                                            root.myAvatar = window.myAvatar || "";

                                            passwordInput.text = "";
                                            currentPasswordInput.text = "";
                                            console.log("✨ 全局同步完成：", window.myUserName, window.myBio);
                                        } else {
                                            console.error("❌ 更新失败");
                                        }
                                    });
                                }
                            }
                        }
                    }
                }
            }

            // --- 3. 底部好友码 ---
            Rectangle {
                Layout.fillWidth: true; Layout.leftMargin: 30; Layout.rightMargin: 30
                Layout.preferredHeight: 80; radius: 12
                color: window.sidebarColor // 深色背景

                RowLayout {
                    anchors.fill: parent; anchors.margins: 20
                    ColumnLayout {
                        spacing: 2
                        Label { text: "ID / 邀请码"; color: window.subtitleColor; font.pixelSize: 10 }
                        Text { text: root.myFriendCode; color: window.primaryColor; font.pixelSize: 20; font.bold: true }
                    }
                    Item { Layout.fillWidth: true }
                    Text { text: "📋"; font.pixelSize: 20; MouseArea { anchors.fill: parent; onClicked: console.log("Copy Code") } }
                }
            }
            Item { Layout.preferredHeight: 30 }
        }
    }
}
