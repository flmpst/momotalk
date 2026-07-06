import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    modal: true
    title: "群组管理"
    width: 450
    height: 550

    background: Rectangle {
        radius: 10
        color: window.surfaceColor
        border.color: window.primaryColor
    }

    property string groupId: ""
    property string groupName: ""
    property string groupCode: ""
    property string announcement: ""
    property bool isAdmin: false
    property bool isOwner: false
    property string currentUserId: ""
    property var members: []

    signal leaveGroup()
    signal kickMember(string memberId)
    signal destroyGroup()
    signal refreshMembers()
    signal updateAnnouncement(string announcement)
    signal changeMemberRole(string targetUserId, string newRole)

    ColumnLayout {
        anchors.fill: parent
        spacing: 15

        // 群组信息
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 160
            radius: 8
            color: window.surfaceVariantColor
            border.color: window.dividerColor
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 15
                spacing: 8

                Label {
                    text: "群组信息"
                    font.pixelSize: 14
                    font.bold: true
                    color: window.textColor
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        spacing: 3

                        Label {
                            text: "群名称"
                            font.pixelSize: 11
                            color: window.subtitleColor
                        }

                        Label {
                            text: root.groupName
                            font.pixelSize: 14
                            font.bold: true
                            color: window.textColor
                        }
                    }

                    ColumnLayout {
                        spacing: 3

                        Label {
                            text: "邀请码"
                            font.pixelSize: 11
                            color: window.subtitleColor
                        }

                        Label {
                            text: root.groupCode
                            font.pixelSize: 14
                            font.bold: true
                            color: window.primaryColor
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // 复制邀请码按钮
                    Button {
                        text: "📋"
                        Layout.preferredWidth: 35
                        Layout.preferredHeight: 35
                        font.pixelSize: 16

                        contentItem: Text {
                            text: parent.text
                            color: window.primaryColor
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        background: Rectangle {
                            radius: 17
                            color: parent.pressed ? Qt.lighter(window.primaryColor, 1.5) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.8) : window.surfaceColor)
                            border.color: window.primaryColor
                            border.width: 1
                        }

                        onClicked: {
                            console.log("复制邀请码:", root.groupCode);
                        }
                    }
                }

                // 群公告
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        spacing: 5

                        Label {
                            text: "群公告"
                            font.pixelSize: 11
                            color: window.subtitleColor
                        }

                        // 编辑公告按钮（仅管理员显示）
                        Button {
                            text: "✏️"
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            font.pixelSize: 11
                            visible: root.isAdmin

                            contentItem: Text {
                                text: parent.text
                                color: window.primaryColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            background: Rectangle {
                                radius: 10
                                color: "transparent"
                            }

                            onClicked: {
                                announcementEdit.visible = true;
                                announcementEdit.focus = true;
                            }
                        }
                    }

                    // 公告显示模式
                    Label {
                        id: announcementLabel
                        Layout.fillWidth: true
                        text: root.announcement || "暂无公告"
                        font.pixelSize: 12
                        color: window.textSecondaryColor
                        wrapMode: Text.Wrap
                        visible: !announcementEdit.visible
                    }

                    // 公告编辑模式
                    TextField {
                        id: announcementEdit
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        text: root.announcement
                        visible: false
                        color: window.textColor
                        placeholderText: "输入群公告..."
                        placeholderTextColor: window.subtitleColor

                        background: Rectangle {
                            radius: 6
                            color: window.surfaceColor
                            border.color: announcementEdit.activeFocus ? window.primaryColor : window.dividerColor
                            border.width: announcementEdit.activeFocus ? 2 : 1
                        }

                        onAccepted: saveAnnouncement()
                        onEditingFinished: {
                            if (visible) {
                                visible = false;
                            }
                        }
                    }

                    // 保存/取消按钮组
                    RowLayout {
                        Layout.fillWidth: true
                        visible: announcementEdit.visible
                        spacing: 5

                        Button {
                            text: "取消"
                            Layout.preferredWidth: 50
                            Layout.preferredHeight: 24
                            font.pixelSize: 11

                            contentItem: Text {
                                text: parent.text
                                color: window.textSecondaryColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            background: Rectangle {
                                radius: 6
                                color: parent.pressed ? window.dividerColor : (parent.hovered ? window.surfaceVariantColor : window.surfaceVariantColor)
                            }

                            onClicked: {
                                announcementEdit.text = root.announcement;
                                announcementEdit.visible = false;
                            }
                        }

                        Button {
                            text: "保存"
                            Layout.preferredWidth: 50
                            Layout.preferredHeight: 24
                            font.pixelSize: 11

                            contentItem: Text {
                                text: parent.text
                                color: window.surfaceColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            background: Rectangle {
                                radius: 6
                                color: parent.pressed ? "#e68598" : (parent.hovered ? "#ff8da8" : window.primaryColor)
                            }

                            onClicked: saveAnnouncement()
                        }
                    }
                }
            }
        }

        // 成员列表
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true

                Label {
                    text: "群成员 (" + root.members.length + ")"
                    font.pixelSize: 12
                    color: window.textSecondaryColor
                }

                Item { Layout.fillWidth: true }

                Button {
                    text: "刷新"
                    Layout.preferredWidth: 60
                    Layout.preferredHeight: 28
                    font.pixelSize: 11

                    contentItem: Text {
                        text: parent.text
                        color: window.primaryColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        radius: 6
                        color: parent.pressed ? Qt.lighter(window.primaryColor, 1.5) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.8) : window.surfaceColor)
                        border.color: window.primaryColor
                        border.width: 1
                    }

                    onClicked: root.refreshMembers()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: window.surfaceVariantColor
                radius: 8
                border.color: window.dividerColor
                border.width: 1

                ScrollView {
                    anchors.fill: parent
                    clip: true

                    ColumnLayout {
                        width: parent.width
                        spacing: 5

                        Repeater {
                            model: root.members

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 55
                                radius: 6
                                color: window.surfaceColor
                                border.color: window.dividerColor
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 10

                                    // 头像
                                    Rectangle {
                                        width: 35
                                        height: 35
                                        radius: 17
                                        color: modelData.isAdmin ? window.primaryColor : window.textSecondaryColor

                                        Text {
                                            text: modelData.userName[0] || "?"
                                            color: window.surfaceColor
                                            font.bold: true
                                            anchors.centerIn: parent
                                        }
                                    }

                                    // 用户信息
                                    ColumnLayout {
                                        spacing: 2

                                        Label {
                                            text: modelData.userName
                                            font.pixelSize: 14
                                            font.bold: modelData.isAdmin
                                            color: window.textColor
                                        }

                                        Label {
                                            text: modelData.isAdmin ? "管理员" : "成员"
                                            font.pixelSize: 10
                                            color: modelData.isAdmin ? window.primaryColor : window.subtitleColor
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // 管理员/成员切换（仅群主操作）
                                    Button {
                                        text: modelData.isAdmin ? "取消管理" : "设为管理"
                                        Layout.preferredWidth: 70
                                        Layout.preferredHeight: 28
                                        font.pixelSize: 11
                                        visible: root.isOwner && !modelData.isAdmin !== undefined && modelData.userId !== root.currentUserId

                                        contentItem: Text {
                                            text: parent.text
                                            color: modelData.isAdmin ? "#FF8F00" : window.primaryColor
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }

                                        background: Rectangle {
                                            radius: 6
                                            color: parent.pressed ? Qt.lighter(window.surfaceColor, 1.5) : (parent.hovered ? Qt.lighter(window.surfaceColor, 1.8) : window.surfaceColor)
                                            border.color: window.dividerColor
                                            border.width: 1
                                        }

                                        onClicked: root.changeMemberRole(modelData.userId, modelData.isAdmin ? "MEMBER" : "ADMIN")
                                    }

                                    // 踢人按钮（仅管理员显示，且不能踢自己）
                                    Button {
                                        text: "踢出"
                                        Layout.preferredWidth: 50
                                        Layout.preferredHeight: 28
                                        font.pixelSize: 11
                                        visible: root.isAdmin && !modelData.isAdmin && modelData.userId !== root.currentUserId

                                        contentItem: Text {
                                            text: parent.text
                                            color: window.errorColor
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }

                                        background: Rectangle {
                                            radius: 6
                                            color: parent.pressed ? Qt.lighter(window.primaryColor, 1.5) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.8) : window.surfaceColor)
                                            border.color: window.errorColor
                                            border.width: 1
                                        }

                                        onClicked: root.kickMember(modelData.userId)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // 操作按钮
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 10

            Button {
                text: "关闭"
                Layout.preferredWidth: 80
                Layout.preferredHeight: 35

                contentItem: Text {
                    text: parent.text
                    color: window.textSecondaryColor
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 8
                    color: parent.pressed ? window.dividerColor : (parent.hovered ? window.surfaceVariantColor : window.surfaceVariantColor)
                }

                onClicked: root.close()
            }

            // 退出群组按钮
            Button {
                text: "退出群组"
                Layout.preferredWidth: 90
                Layout.preferredHeight: 35

                contentItem: Text {
                    text: parent.text
                    color: window.errorColor
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 8
                    color: parent.pressed ? Qt.lighter(window.primaryColor, 1.5) : (parent.hovered ? Qt.lighter(window.primaryColor, 1.8) : window.surfaceColor)
                    border.color: window.errorColor
                    border.width: 1
                }

                onClicked: root.leaveGroup()
            }

            // 解散群组按钮（仅管理员显示）
            Button {
                id: destroyBtn
                text: "解散群组"
                Layout.preferredWidth: 90
                Layout.preferredHeight: 35
                visible: root.isAdmin

                contentItem: Text {
                    text: parent.text
                    color: window.surfaceColor
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 8
                    color: destroyBtn.pressed ? Qt.darker(window.errorColor, 1.2) : (destroyBtn.hovered ? window.errorColor : window.errorColor)
                }

                onClicked: root.destroyGroup()
            }
        }
    }

    // 保存公告函数
    function saveAnnouncement() {
        var newAnnouncement = announcementEdit.text.trim();
        root.announcement = newAnnouncement;
        announcementEdit.visible = false;
        root.updateAnnouncement(newAnnouncement);
    }
}
