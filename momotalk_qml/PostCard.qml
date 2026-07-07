import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

Rectangle {
    id: root
    color: window.surfaceColor
    radius: 12
    border.color: window.dividerColor
    border.width: 1

    property string postId: ""
    property string postUserId: ""
    property string userName: ""
    property string userAvatar: ""
    property string content: ""
    property string createdAt: ""
    property int likesCount: 0
    property int commentsCount: 0
    property bool liked: false
    property string currentUserId: ""
    property var images: []
    property string video: ""
    property string serverUrl: ""

    signal likeClicked(string postId)
    signal commentClicked(string postId)
    signal userClicked(string userId)
    signal deleteClicked(string postId)

    implicitHeight: contentCol.implicitHeight + 32
    implicitWidth: 300

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8

        // Header
        RowLayout {
            spacing: 10

            Rectangle {
                width: 40; height: 40; radius: 20
                color: window.surfaceVariantColor
                Text {
                    anchors.centerIn: parent
                    text: root.userName.length > 0 ? root.userName[0] : "?"
                    color: window.textColor
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.userClicked(root.postUserId)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: root.userName
                    font.pixelSize: 15
                    font.bold: true
                    color: window.textColor
                }
                Text {
                    text: "@" + root.userName.toLowerCase().replace(/ /g, "_")
                    font.pixelSize: 13
                    color: window.subtitleColor
                }
            }

            Text {
                text: root.createdAt
                font.pixelSize: 12
                color: window.subtitleColor
            }
        }

        // Content
        Text {
            text: root.content
            font.pixelSize: 15
            color: window.textColor
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            visible: text !== ""
        }

        // Images
        PostMedia {
            Layout.fillWidth: true
            Layout.preferredHeight: root.images.length > 0 ? (root.images.length <= 2 ? 100 : 200) : 0
            Layout.fillHeight: false
            images: root.images
            serverUrl: root.serverUrl
            visible: root.images.length > 0
        }

        // Video
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.video !== "" ? 200 : 0
            Layout.fillHeight: false
            radius: 8
            clip: true
            visible: root.video !== ""
            color: "#000"

            Video {
                id: postVideo
                anchors.fill: parent
                source: root.video !== "" ? (() => {
                    var url = root.video
                    if (url.indexOf("/uploads/") === 0) return root.serverUrl + url
                    if (url.indexOf("http") === 0) return url
                    if (url.indexOf("file:///") === 0) return url
                    return root.serverUrl + url
                })() : ""
                autoPlay: false
                fillMode: VideoOutput.PreserveAspectFit
            }

            Text {
                anchors.centerIn: parent
                text: "▶"
                font.pixelSize: 40
                color: "white"
                opacity: 0.8
                visible: postVideo.playbackState !== Video.PlayingState
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (postVideo.playbackState === Video.PlayingState)
                        postVideo.pause()
                    else
                        postVideo.play()
                }
            }
        }

        // Actions
        RowLayout {
            spacing: 24

            // Like
            Item {
                Layout.preferredWidth: 60
                Layout.preferredHeight: 24
                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: root.liked ? "❤️" : "🤍"
                        font.pixelSize: 16
                    }
                    Text {
                        text: root.likesCount > 0 ? root.likesCount : ""
                        font.pixelSize: 13
                        color: root.liked ? "#FF6B8B" : window.subtitleColor
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.likeClicked(root.postId)
                }
            }

            // Comment
            Item {
                Layout.preferredWidth: 60
                Layout.preferredHeight: 24
                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { text: "💬"; font.pixelSize: 16 }
                    Text {
                        text: root.commentsCount > 0 ? root.commentsCount : ""
                        font.pixelSize: 13
                        color: window.subtitleColor
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.commentClicked(root.postId)
                }
            }

            // Delete (own post only)
            Item { Layout.fillWidth: true }
            Text {
                text: "⋯"
                font.pixelSize: 18
                color: window.subtitleColor
                visible: root.currentUserId !== "" && root.currentUserId === root.postUserId
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.deleteClicked(root.postId)
                }
            }
        }
    }
}
