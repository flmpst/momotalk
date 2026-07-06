import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: registerRoot
    anchors.fill: parent
    color: window.bgColor

    signal registerSucceeded(var user)
    signal backToLogin()

    property var logicFunc: null

    ColumnLayout {
        anchors.centerIn: parent
        width: 300
        spacing: 15

        Label {
            text: "新用户注册"
            font.pixelSize: 24
            font.bold: true
            color: window.primaryColor
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 10
        }

        // --- 用户名输入 ---
        TextField {
            id: regName
            placeholderText: "请输入用户名"
            color: window.textColor
            placeholderTextColor: window.subtitleColor
            Layout.fillWidth: true
            Layout.preferredHeight: 45
            background: Rectangle {
                radius: 8
                color: window.surfaceColor
                border.color: regName.activeFocus ? window.primaryColor : window.borderColor
                border.width: regName.activeFocus ? 2 : 1
            }
        }

        // --- 密码输入 ---
        TextField {
            id: regPwd
            placeholderText: "设置密码"
            echoMode: TextField.Password
            color: window.textColor
            placeholderTextColor: window.subtitleColor
            Layout.fillWidth: true
            Layout.preferredHeight: 45
            background: Rectangle {
                radius: 8
                color: window.surfaceColor
                border.color: regPwd.activeFocus ? window.primaryColor : window.borderColor
                border.width: regPwd.activeFocus ? 2 : 1
            }
        }

        Item { Layout.preferredHeight: 10 }

        // --- 错误提示 ---
        Text {
            id: errorText
            text: ""
            color: "#f44336"
            font.pixelSize: 13
            wrapMode: Text.Wrap
            visible: text !== ""
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
        }

        // --- 提交按钮 ---
        Button {
            id: regBtn
            text: "确 认 入 职"
            Layout.fillWidth: true
            Layout.preferredHeight: 45

            background: Rectangle {
                color: parent.pressed ? window.primaryDarkColor : (parent.hovered ? window.primaryLightColor : window.primaryColor)
                radius: 8
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            contentItem: Text {
                text: parent.text
                color: window.surfaceColor
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            onClicked: {
                console.log("👉 [Debug] 点击了注册按钮");
                errorText.text = "";

                if (regName.text.trim() === "" || regPwd.text.trim() === "") {
                    console.log("⚠️ 名字或密码为空");
                    return;
                }

                if (logicFunc !== null) {
                    console.log("🚀 正在调用 handleRegister...");
                    logicFunc.handleRegister(regName.text, regPwd.text, function(err) {
                        if (err) {
                            errorText.text = err;
                        }
                    });
                } else {
                    console.error("❌ 错误：logicFunc 丢失！尝试直接访问全局 func...");
                    func.handleRegister(regName.text, regPwd.text, function(err) {
                        if (err) {
                            errorText.text = err;
                        }
                    });
                }
            }
        }

        // --- 返回按钮 ---
        Text {
            text: "已有账号？返回登录"
            color: window.accent
            font.pixelSize: 14
            Layout.alignment: Qt.AlignHCenter

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: registerRoot.backToLogin()
            }
        }
    }
}
