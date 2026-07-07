import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    property var modelData
    property string myFriendCode
    property string currentId: ""
    property bool isMobile: false  // 新增：移动端标识
    signal userSelected(string uid, string name, var msg)
    signal addContactClicked()
    signal searchClicked()
    signal friendRequestsClicked()
    signal joinGroupClicked()
    signal createGroupClicked()
    signal logoutClicked()
    signal pinToggled(string convId)
    signal muteToggled(string convId)

    Menu {
        id: contextMenu
        property string convId: ""
        property bool currentPinned: false
        property bool currentMuted: false

        MenuItem {
            text: contextMenu.currentPinned ? "\uD83D\uDCCC 取消置顶" : "\uD83D\uDCCC 置顶对话"
            onTriggered: root.pinToggled(contextMenu.convId)
        }
        MenuItem {
            text: contextMenu.currentMuted ? "\uD83D\uDD07 取消静音" : "\uD83D\uDD07 消息免打扰"
            onTriggered: root.muteToggled(contextMenu.convId)
        }
    }

    ColumnLayout {
        anchors.fill: parent; spacing: 0

        // Header
        // 1. 调整 Header 里的按钮位置
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 70
            color: window.primaryColor

            // 标题和 ID 的容器，增加右侧内边距防止被按钮遮挡
            ColumnLayout {
                anchors.left: parent.left
                anchors.right: addBtn.left // 👈 文字区域结束在加号按钮左边
                anchors.leftMargin: 15
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Label {
                    text: "MoMoTalk"
                    color: window.surfaceColor; font.bold: true; font.pixelSize: 16
                }
                Label {
                    text: "ID: " + root.myFriendCode
                    color: window.surfaceColor; font.pixelSize: 10; opacity: 0.9
                }
            }

            // 1. 登出按钮（仅移动端显示）
            Button {
                id: logoutBtn
                width: 32; height: 32
                anchors.right: addBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: root.isMobile  // 仅移动端显示

                contentItem: Text {
                    text: "×"
                    color: window.surfaceColor
                    font.pixelSize: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 16
                    color: logoutBtn.pressed ? "#ff6f91" : (logoutBtn.hovered ? "#ff8da8" : window.primaryLightColor)
                    border.color: window.surfaceColor; border.width: 1
                }

                onClicked: root.logoutClicked()
            }

            // 主题切换按钮
            Button {
                id: themeBtn
                width: 32; height: 32
                anchors.right: addBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                contentItem: Text {
                    text: window._themeMode === 0 ? "🔄" : (window.darkMode ? "☀" : "☾")
                    color: window.surfaceColor
                    font.pixelSize: 16
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 16
                    color: themeBtn.pressed ? Qt.darker(window.primaryColor, 1.2) : (themeBtn.hovered ? Qt.lighter(window.primaryColor, 1.1) : "transparent")
                    border.color: window.surfaceColor; border.width: 1
                }

                onClicked: window.toggleTheme()
            }

            // 2. 加号按钮
            Button {
                id: addBtn
                width: 32; height: 32
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                contentItem: Text {
                    text: "+"
                    color: window.surfaceColor
                    font.pixelSize: 22; font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    topPadding: -1
                }

                background: Rectangle {
                    radius: 16
                    color: addBtn.pressed ? "#ff6f91" : (addBtn.hovered ? "#ff8da8" : window.primaryLightColor)
                    border.color: window.surfaceColor; border.width: 1
                }

                onClicked: addMenu.open()

                Menu {
                    id: addMenu
                    y: addBtn.height + 5

                    background: Rectangle {
                        color: window.surfaceColor
                        border.color: window.primaryColor
                        border.width: 1
                        radius: 5
                    }

                    MenuItem {
                        text: "搜索"
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            leftPadding: 12; rightPadding: 12
                            topPadding: 8; bottomPadding: 8
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            color: parent.highlighted ? window.primaryColor : "transparent"
                            radius: 3
                        }
                        onTriggered: root.searchClicked()
                    }
                    MenuItem {
                        text: "添加好友"
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            color: parent.highlighted ? window.primaryColor : "transparent"
                            radius: 3
                        }
                        onTriggered: root.addContactClicked()
                    }
                    MenuItem {
                        text: "好友请求"
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            leftPadding: 12; rightPadding: 12
                            topPadding: 8; bottomPadding: 8
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            color: parent.highlighted ? window.primaryColor : "transparent"
                            radius: 3
                        }
                        onTriggered: root.friendRequestsClicked()
                    }
                    MenuItem {
                        text: "加入群组"
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            color: parent.highlighted ? window.primaryColor : "transparent"
                            radius: 3
                        }
                        onTriggered: root.joinGroupClicked()
                    }
                    MenuItem {
                        text: "创建群组"
                        contentItem: Text {
                            text: parent.text
                            color: window.textColor
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            color: parent.highlighted ? window.primaryColor : "transparent"
                            radius: 3
                        }
                        onTriggered: root.createGroupClicked()
                    }
                }
            }
        }
        // List
        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; color: window.surfaceColor
            ListView {
                id: view; anchors.fill: parent; model: root.modelData; clip: true
                delegate: Item {
                    width: view.width; height: 70
                    Rectangle {
                        anchors.fill: parent
                        color: (root.currentId === (model.convId || model.targetId)) ? window.primaryLightColor : window.surfaceColor
                    }
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10
                        Item {
                            width: 45; height: 45
                            Rectangle {
                                width: 45; height: 45; radius: 25
                                color: (model.type === "GROUP") ? window.primaryColor : window.surfaceVariantColor
                                Text {
                                    text: (model.type === "GROUP") ? "👥" : model.name[0]
                                    anchors.centerIn: parent
                                    color: window.textColor
                                    font.pixelSize: (model.type === "GROUP") ? 20 : 18
                                }
                            }
                            Rectangle {
                                width: 12; height: 12; radius: 6
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                color: model.online === true ? "#4CAF50" : "#9E9E9E"
                                border.color: window.surfaceColor
                                border.width: 2
                                visible: model.type !== "GROUP"
                            }
                        }
                        ColumnLayout {
                            RowLayout {
                                spacing: 4
                                Label {
                                    text: model.name
                                    font.bold: true
                                    color: window.textColor
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                                Label {
                                    text: "\uD83D\uDCCC"
                                    font.pixelSize: 12
                                    visible: model.pinned === true
                                }
                                Label {
                                    text: "\uD83D\uDD07"
                                    font.pixelSize: 12
                                    visible: model.muted === true
                                }
                            }
                            Label {
                                text: model.lastMsgContent || model.content || ""
                                color: window.textSecondaryColor
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        // 群组标识
                        Text {
                            text: "👥"
                            font.pixelSize: 14
                            visible: model.type === "GROUP"
                            Layout.alignment: Qt.AlignRight
                        }
                        // 未读计数
                        Rectangle {
                            visible: (model.unreadCount || 0) > 0
                            width: Math.max(unreadText.implicitWidth + 12, 20); height: 20; radius: 10
                            color: window.errorColor
                            Layout.alignment: Qt.AlignRight
                            Text {
                                id: unreadText
                                anchors.centerIn: parent
                                text: (model.unreadCount || 0) > 99 ? "99+" : String(model.unreadCount || 0)
                                color: "white"; font.pixelSize: 11; font.bold: true
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                contextMenu.convId = model.convId || model.targetId;
                                contextMenu.currentPinned = model.pinned === true;
                                contextMenu.currentMuted = model.muted === true;
                                contextMenu.popup();
                            } else {
                                root.userSelected(model.convId || model.targetId, model.name, model);
                            }
                        }
                    }
                }
            }
        }
    }
}
