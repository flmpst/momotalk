import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import QtCore

Rectangle {
    id: loginRoot
    anchors.fill: parent
    color: window.bgColor

    signal loginSucceeded(var user, string finalUrl)
    signal goToRegister()

    Settings {
        id: appSettings
        property alias userName: nameInput.text
        property string passwordHash: ""
    }

    // 简单的字符替换"加密"
    function encodePassword(pwd) {
        var result = "";
        for (var i = 0; i < pwd.length; i++) {
            result += String.fromCharCode(pwd.charCodeAt(i) + 1);
        }
        return result;
    }

    function decodePassword(hash) {
        var result = "";
        for (var i = 0; i < hash.length; i++) {
            result += String.fromCharCode(hash.charCodeAt(i) - 1);
        }
        return result;
    }

    Component.onCompleted: {
        // 加载保存的密码
        if (appSettings.passwordHash !== "") {
            pwdInput.text = decodePassword(appSettings.passwordHash);
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 15
        width: 300

        Label {
            text: "MoMoTalk Terminal"
            font.pixelSize: 28; font.bold: true; color: window.primaryColor
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 10
        }

        // --- 用户名 ---
        ColumnLayout {
            spacing: 5
            Label { text: "用户名"; color: window.textColor; font.pixelSize: 11 }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 45
                color: window.surfaceColor; radius: 8; border.color: window.borderColor
                TextInput {
                    id: nameInput
                    anchors.fill: parent; anchors.margins: 10
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 16; color: window.textColor; selectByMouse: true
                }
            }
        }

        // --- 密码框 ---
        ColumnLayout {
            spacing: 5
            Label { text: "密码:"; color: window.textColor; font.pixelSize: 11 }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 45
                color: window.surfaceColor; radius: 8; border.color: window.borderColor
                TextInput {
                    id: pwdInput
                    anchors.fill: parent; anchors.margins: 10
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 16; color: window.textColor
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    selectByMouse: true
                    onAccepted: loginBtn.clicked()
                    onTextChanged: {
                        // 密码变化时保存
                        if (text !== "") {
                            appSettings.passwordHash = encodePassword(text);
                        } else {
                            appSettings.passwordHash = "";
                        }
                    }
                }
            }
        }

        Item { Layout.preferredHeight: 10 } // 占位

        Button {
            id: loginBtn
            text: "登 录"
            Layout.fillWidth: true; Layout.preferredHeight: 45

            background: Rectangle {
                color: parent.down ? window.primaryDarkColor : window.primaryColor
                radius: 8
            }

            contentItem: Text {
                text: parent.text; color: window.surfaceColor; font.bold: true
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }

            onClicked: {
                var name = nameInput.text.trim();
                var pwd = pwdInput.text.trim();
                var host = window.serverUrl;

                if (name === "" || pwd === "") {
                    errorLabel.text = "姓名和密码都不能为空哦";
                    return;
                }

                enabled = false;
                loginBtn.text = "正在登录...";

                var xhr = new XMLHttpRequest();
                xhr.open("POST", host + "/api/auth/login"); // 新 API 端点
                xhr.setRequestHeader("Content-Type", "application/json");
                xhr.timeout = 5000;

                xhr.onreadystatechange = function() {
                    if (xhr.readyState === XMLHttpRequest.DONE) {
                        loginBtn.enabled = true;
                        loginBtn.text = "登 录";
                        if (xhr.status === 200) {
                            try {
                                var resp = JSON.parse(xhr.responseText);
                                var user = (resp.success && resp.data) ? resp.data : resp;
                                loginSucceeded(user, host);
                            } catch(e) {
                                errorLabel.text = "提示: 解析响应失败";
                            }
                        } else {
                            var errorMsg = "连接失败";
                            try {
                                var err = JSON.parse(xhr.responseText);
                                if (err.error && err.error.message) {
                                    errorMsg = err.error.message;
                                }
                            } catch(e) {}
                            errorLabel.text = "提示: " + errorMsg;
                        }
                    }
                }

                xhr.send(JSON.stringify({
                    "name": name,
                    "password": pwd
                }));
            }
        }

        Label {
            id: errorLabel
            color: window.errorColor
            font.pixelSize: 12
            visible: text !== ""
            Layout.alignment: Qt.AlignHCenter
        }

        Button {
            text: "第一次来？点我注册"
            flat: true
            Layout.fillWidth: true
            contentItem: Text {
                text: parent.text
                color: window.accent
                font.pixelSize: 12
                font.underline: true
                horizontalAlignment: Text.AlignHCenter
            }
            onClicked: loginRoot.goToRegister()
        }
    }
}