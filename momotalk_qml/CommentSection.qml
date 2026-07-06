import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: window.surfaceVariantColor

    property string postId: ""
    property var comments: []
    signal addComment(string postId, string content)

    implicitHeight: commentCol.implicitHeight + 20

    ColumnLayout {
        id: commentCol
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            text: "评论 (" + root.comments.length + ")"
            font.pixelSize: 14
            font.bold: true
            color: window.textColor
        }

        Repeater {
            model: root.comments
            RowLayout {
                spacing: 8

                Rectangle {
                    width: 28; height: 28; radius: 14
                    color: window.surfaceVariantColor
                    Text {
                        anchors.centerIn: parent
                        text: modelData.userName ? modelData.userName[0] : "?"
                        font.pixelSize: 12
                        color: window.textColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Row {
                        spacing: 8
                        Text {
                            text: modelData.userName || ""
                            font.pixelSize: 13
                            font.bold: true
                            color: window.textColor
                        }
                        Text {
                            text: modelData.createdAt || ""
                            font.pixelSize: 11
                            color: window.subtitleColor
                        }
                    }

                    Text {
                        text: modelData.content || ""
                        font.pixelSize: 14
                        color: window.textColor
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Comment input
        RowLayout {
            spacing: 8

            TextField {
                id: commentInput
                Layout.fillWidth: true
                placeholderText: "输入评论..."
                placeholderTextColor: window.subtitleColor
                color: window.textColor
                background: Rectangle {
                    color: window.surfaceColor
                    radius: 16
                }
                onAccepted: {
                    if (text.trim().length > 0) {
                        root.addComment(root.postId, text.trim())
                        text = ""
                    }
                }
            }

            Button {
                text: "发送"
                flat: true
                enabled: commentInput.text.trim().length > 0
                contentItem: Text {
                    text: parent.text
                    color: parent.enabled ? window.primaryColor : window.subtitleColor
                    font.bold: true
                }
                onClicked: {
                    root.addComment(root.postId, commentInput.text.trim())
                    commentInput.text = ""
                }
            }
        }
    }
}
