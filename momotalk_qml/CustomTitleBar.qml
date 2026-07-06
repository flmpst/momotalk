import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

Rectangle {
    id: titleBar
    height: 32
    color: window.primaryColor
    property var windowRoot
    signal logoutClicked()

    DragHandler {
        onActiveChanged: if(active) windowRoot.startSystemMove()
        target: null
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Button {
            id: logoutBtn
            width: 60; height: 32
            background: Rectangle {
                color: logoutBtn.hovered ? window.primaryDarkColor : "transparent"
            }
            contentItem: Text {
                text: "退出"; color: "white"; font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            onClicked: titleBar.logoutClicked()
        }

        Item { Layout.fillWidth: true }

        Button {
            id: minBtn
            width: 46; height: 32
            background: Rectangle {
                color: minBtn.hovered ? window.primaryDarkColor : "transparent"
            }
            contentItem: Text {
                text: "─"; color: "white"; font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            onClicked: windowRoot.showMinimized()
        }

        Button {
            id: maxBtn
            width: 46; height: 32
            background: Rectangle {
                color: maxBtn.hovered ? window.primaryDarkColor : "transparent"
            }
            contentItem: Text {
                text: "□"; color: "white"; font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            onClicked: {
                windowRoot.visibility = windowRoot.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
            }
        }

        Button {
            id: closeBtn
            width: 46; height: 32
            background: Rectangle {
                color: closeBtn.hovered ? "#e81123" : "transparent"
            }
            contentItem: Text {
                text: "✕"; color: "white"; font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            onClicked: windowRoot.close()
        }
    }
}
