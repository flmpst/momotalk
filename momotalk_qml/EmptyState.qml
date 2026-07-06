import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: "transparent"

    signal createPost()

    Column {
        anchors.centerIn: parent
        spacing: 12

        Text {
            text: "✿"
            font.pixelSize: 64
            color: window.primaryColor
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: "FruLink"
            font.pixelSize: 24
            font.bold: true
            color: window.textColor
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: "暂无帖子"
            font.pixelSize: 16
            color: window.subtitleColor
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: "发布第一条帖子吧！"
            font.pixelSize: 14
            color: window.subtitleColor
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Button {
            text: "发布帖子"
            anchors.horizontalCenter: parent.horizontalCenter
            background: Rectangle {
                color: window.primaryColor
                radius: 8
            }
            contentItem: Text {
                text: parent.text
                color: "white"
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: root.createPost()
        }
    }
}
