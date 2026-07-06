import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    implicitWidth: 200 // 建议给一个默认宽度
    Layout.fillHeight: true
    color: window.sidebarColor

    // 定义全局属性（由父窗口或 main.qml 传入）
    property var window: null
    property var func: null
    property string myUserId: ""
    property string myUserName: ""
    property string myFriendCode: ""
    property string myAvatar: ""
    property string myBio: ""
    property string myRole: "user"
    property int currentPage: 0
    property bool hasPendingRequests: false

    signal pageChanged(int page)
    signal showFriendRequests()
    signal openAdminPanel()

    // 使用 ColumnLayout 撑满整个 Rectangle
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // --- 1. 用户信息头部 (固定高度) ---
        Rectangle {
            id: headerArea
            Layout.fillWidth: true
            Layout.preferredHeight: 160
            color: window.sidebarHeaderColor

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 12

                // 头像占位符 + 好友请求徽标
                Rectangle {
                    width: 70
                    height: 70
                    radius: 35
                    color: window.primaryColor
                    border.color: window.textColor
                    border.width: 3
                    Layout.alignment: Qt.AlignHCenter

                    Text {
                        text: root.myUserName ? root.myUserName[0].toUpperCase() : "?"
                        color: window.textColor
                        font.pixelSize: 28
                        font.bold: true
                        anchors.centerIn: parent
                    }

                    Rectangle {
                        id: friendRequestBadge
                        width: 20; height: 20; radius: 10
                        color: "#f44336"
                        border.color: "white"; border.width: 2
                        anchors.top: parent.top; anchors.right: parent.right
                        visible: root.hasPendingRequests
                        Text {
                            text: "!"
                            color: "white"; font.bold: true; font.pixelSize: 12
                            anchors.centerIn: parent
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.showFriendRequests()
                        }
                    }
                }

                // 名字和个性签名预览
                ColumnLayout {
                    spacing: 4
                    Layout.alignment: Qt.AlignHCenter

                    Text {
                        text: root.myUserName || "未登录"
                        color: window.textColor
                        font.pixelSize: 16
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: root.myBio || "还没有签名哦"
                        color: window.textSecondaryColor
                        font.pixelSize: 11
                        Layout.preferredWidth: 160
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        Layout.alignment: Qt.AlignHCenter
                    }

                    // 管理员标识
                    Rectangle {
                        visible: root.myRole === "admin"
                        width: adminLabel.width + 16
                        height: 18
                        radius: 9
                        color: "#FF8F00"
                        Layout.alignment: Qt.AlignHCenter
                        Text {
                            id: adminLabel
                            anchors.centerIn: parent
                            text: "管理员"
                            color: "white"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }
        }

        // 顶开间距
        Item { Layout.preferredHeight: 15 }

        // --- 2. 菜单导航区 (占据所有剩余空间) ---
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true // 👈 关键：吃掉中间所有空间
            Layout.alignment: Qt.AlignTop
            spacing: 8

            // 按钮工厂函数组件，减少重复代码
            component MenuButton : Rectangle {
                property string icon: ""
                property string label: ""
                property int pageIndex: 0
                property bool btnVisible: true
                visible: btnVisible

                Layout.fillWidth: true
                Layout.preferredHeight: 50
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                radius: 8
                color: root.currentPage === pageIndex ? window.primaryColor : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 15
                    spacing: 12

                    Text { text: icon; font.pixelSize: 18; color: window.textColor }
                    Text { text: label; color: window.textColor; font.pixelSize: 14; font.bold: root.currentPage === pageIndex }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.currentPage = pageIndex;
                        root.pageChanged(pageIndex);
                    }
                }
            }

            MenuButton { icon: "💬"; label: "聊天"; pageIndex: 0 }
            MenuButton { icon: "📰"; label: "动态"; pageIndex: 1 }
            MenuButton { icon: "👤"; label: "我的"; pageIndex: 2 }
            MenuButton { icon: "📱"; label: "设备"; pageIndex: 3 }
            MenuButton { icon: "⚙️"; label: "管理"; pageIndex: 4; btnVisible: root.myRole === "admin" }

            // 弹簧：如果后续有更多按钮，可以把它们往上顶
            Item { Layout.fillHeight: true }
        }

        // --- 3. 底部退出区 (固定在底部) ---
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: window.sidebarColor

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                spacing: 15

                Text { text: "✕"; color: window.errorColor; font.pixelSize: 20; font.bold: true }
                Text { text: "退出登录"; color: window.textColor; font.pixelSize: 14 }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (root.window && root.window.handleLogout) {
                        root.window.handleLogout();
                    }
                }
            }
        }
    }
}
