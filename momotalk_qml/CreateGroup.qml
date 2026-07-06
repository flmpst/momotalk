import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    modal: true
    title: "新建群组"
    width: 400
    height: 500

    background: Rectangle {
        radius: 10
        color: window.surfaceColor
        border.color: window.primaryColor
    }

    property var friendList: []
    signal createGroup(string groupName, var selectedMemberIds)

    ColumnLayout {
        anchors.fill: parent
        spacing: 15

        // 群组名称输入
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            Label {
                text: "群组名称"
                font.pixelSize: 12
                color: window.textSecondaryColor
            }

            TextField {
                id: groupNameInput
                Layout.fillWidth: true
                Layout.preferredHeight: 45
                placeholderText: "输入群组名称..."
                placeholderTextColor: window.subtitleColor
                color: window.textColor

                background: Rectangle {
                    radius: 8
                    color: window.surfaceVariantColor
                    border.color: groupNameInput.activeFocus ? window.primaryColor : window.dividerColor
                    border.width: groupNameInput.activeFocus ? 2 : 1
                }
            }
        }

        // 成员选择
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 5

            Label {
                text: "选择成员"
                font.pixelSize: 12
                color: window.textSecondaryColor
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
                            model: root.friendList

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 50
                                radius: 6
                                color: memberCheck.checked ? window.primaryColor : window.surfaceColor
                                border.color: window.dividerColor
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 10

                                    CheckBox {
                                        id: memberCheck
                                        checked: false

                                        contentItem: Item {}

                                        indicator: Rectangle {
                                            width: 20
                                            height: 20
                                            radius: 10
                                            x: memberCheck.leftPadding
                                            y: parent.height / 2 - height / 2
                                            color: memberCheck.checked ? window.primaryColor : window.surfaceColor
                                            border.color: window.dividerColor
                                            border.width: 1

                                            Text {
                                                text: "✓"
                                                color: window.surfaceColor
                                                font.bold: true
                                                anchors.centerIn: parent
                                                visible: memberCheck.checked
                                            }
                                        }
                                    }

                                    // 头像
                                    Rectangle {
                                        width: 35
                                        height: 35
                                        radius: 17
                                        color: window.textSecondaryColor

                                        Text {
                                            text: modelData.userName[0] || "?"
                                            color: window.surfaceColor
                                            font.bold: true
                                            anchors.centerIn: parent
                                        }
                                    }

                                    // 名字
                                    Label {
                                        text: modelData.userName
                                        font.pixelSize: 14
                                        color: window.textColor
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: memberCheck.checked = !memberCheck.checked
                                }
                            }
                        }
                    }
                }
            }
        }

        // 按钮组
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 10

            Button {
                text: "取消"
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

            Button {
                id: createBtn
                text: "创建"
                Layout.preferredWidth: 80
                Layout.preferredHeight: 35
                enabled: groupNameInput.text.trim() !== ""

                contentItem: Text {
                    text: parent.text
                    color: window.surfaceColor
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 8
                    color: createBtn.pressed ? "#e68598" : (createBtn.hovered ? "#ff8da8" : window.primaryColor)
                }

                onClicked: {
                    var selectedIds = [];
                    for (var i = 0; i < root.friendList.length; i++) {
                        var item = children[0].children[0].children[i].children[0];
                        if (item.children[0].checked) {
                            selectedIds.push(root.friendList[i].userId);
                        }
                    }
                    root.createGroup(groupNameInput.text.trim(), selectedIds);
                }
            }
        }
    }
}
