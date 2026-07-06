import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore


Rectangle {
    id: serverRoot
    anchors.fill: parent
    color: window.bgColor

    signal serverConfirmed(string url)
    Settings {
        property alias lastServer: urlInput.text
    }
    ColumnLayout {
        anchors.centerIn: parent
        width: 320
        spacing: 25

        // --- 标志性 Logo 区域 ---
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10
            Rectangle {
                width: 80; height: 80; radius: 15
                color: window.primaryColor
                Layout.alignment: Qt.AlignHCenter
                Text { text: "S"; color: window.surfaceColor; font.pixelSize: 40; font.bold: true; anchors.centerIn: parent }
            }
            Label {
                text: "MoMoTalk"
                font.pixelSize: 22; font.bold: true; color: window.textColor
                Layout.alignment: Qt.AlignHCenter
            }
        }

        // --- 输入区域 ---
        ColumnLayout {
            spacing: 8
            Label { text: "请输入服务器地址:"; color: window.textColor; font.pixelSize: 12 }

            TextField {
                id: urlInput
                text: "http://localhost:3000"
                placeholderText: "http://1.2.3.4:3000"
                color: window.textColor
                placeholderTextColor: window.subtitleColor
                Layout.fillWidth: true
                Layout.preferredHeight: 45
                selectByMouse: true
                background: Rectangle {
                    radius: 8
                    color: window.surfaceColor
                    border.color: urlInput.activeFocus ? window.primaryColor : window.borderColor
                    border.width: urlInput.activeFocus ? 2 : 1
                }
            }

        }

        Button {
            text: "接入终端 (Connect)"
            Layout.fillWidth: true
            Layout.preferredHeight: 50

            background: Rectangle {
                color: parent.pressed ? window.primaryDarkColor : window.primaryColor
                radius: 8
            }
            contentItem: Text {
                text: parent.text; color: window.surfaceColor; font.bold: true
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }

            onClicked: {
                let host = urlInput.text.trim();
                if (!host.startsWith("http")) host = "http://" + host;
                    if (host.endsWith("/")) host = host.slice(0, -1);
                    serverRoot.serverConfirmed(host);
            }
        }
    }
}
