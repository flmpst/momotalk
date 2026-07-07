import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: window.bgColor

    property string userId: ""
    property string serverUrl: ""
    property var userInfo: ({})
    property var userPosts: []
    property bool isFollowing: false
    property string currentUserId: ""

    signal back()

    function loadUserInfo() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", serverUrl + "/api/users/" + userId)
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var raw = JSON.parse(xhr.responseText)
                    userInfo = (raw && raw.hasOwnProperty("success")) ? raw.data : raw
                    isFollowing = userInfo.isFollowing === true
                } catch(e) {
                    console.log("❌ 解析用户信息失败:", e)
                }
            }
        }
        xhr.send()
    }

    function loadUserPosts() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", serverUrl + "/api/timeline?channel=USER:" + userId)
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var raw = JSON.parse(xhr.responseText)
                    userPosts = (raw && raw.hasOwnProperty("success")) ? raw.data : raw
                } catch(e) {
                    console.log("❌ 解析用户帖子失败:", e)
                }
            }
        }
        xhr.send()
    }

    function toggleFollow() {
        var method = isFollowing ? "DELETE" : "POST"
        var url = isFollowing
            ? serverUrl + "/api/follow/" + userId
            : serverUrl + "/api/follow"
        var xhr = new XMLHttpRequest()
        xhr.open(method, url)
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                isFollowing = !isFollowing
            }
        }
        if (!isFollowing) {
            xhr.send(JSON.stringify({"followingId": userId}))
        } else {
            xhr.send()
        }
    }

    Component.onCompleted: {
        loadUserInfo()
        loadUserPosts()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Header
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            color: window.primaryColor

            RowLayout {
                anchors.fill: parent
                Text {
                    text: "← 返回"
                    color: "white"
                    font.pixelSize: 14
                    Layout.leftMargin: 12
                    MouseArea { anchors.fill: parent; onClicked: root.back() }
                }
                Text {
                    text: userInfo.name || "用户"
                    color: "white"
                    font.bold: true
                    font.pixelSize: 16
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        // Profile
        Column {
            Layout.fillWidth: true
            Layout.margins: 24
            spacing: 12

            Rectangle {
                width: 80; height: 80; radius: 40
                color: window.surfaceVariantColor
                anchors.horizontalCenter: parent.horizontalCenter
                Text {
                    anchors.centerIn: parent
                    text: (userInfo.name || "?")[0]
                    font.pixelSize: 32
                    font.bold: true
                    color: window.textColor
                }
            }

            Text {
                text: userInfo.name || ""
                font.pixelSize: 20
                font.bold: true
                color: window.textColor
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                text: "@" + (userInfo.name || "").toLowerCase().replace(/ /g, "_")
                font.pixelSize: 14
                color: window.subtitleColor
                anchors.horizontalCenter: parent.horizontalCenter
            }

            // 角色标识
            Rectangle {
                visible: userInfo.role === "admin"
                anchors.horizontalCenter: parent.horizontalCenter
                width: roleLabel.width + 16
                height: 20
                radius: 10
                color: "#FF8F00"
                Text {
                    id: roleLabel
                    anchors.centerIn: parent
                    text: "管理员"
                    color: "white"
                    font.pixelSize: 12
                    font.bold: true
                }
            }

            // 封禁标识
            Rectangle {
                visible: userInfo.banned === true
                anchors.horizontalCenter: parent.horizontalCenter
                width: bannedLabel.width + 16
                height: 20
                radius: 10
                color: "#D32F2F"
                Text {
                    id: bannedLabel
                    anchors.centerIn: parent
                    text: "已封禁"
                    color: "white"
                    font.pixelSize: 12
                    font.bold: true
                }
            }

            Text {
                text: userInfo.bio || ""
                font.pixelSize: 14
                color: window.textSecondaryColor
                anchors.horizontalCenter: parent.horizontalCenter
                visible: text !== ""
            }

            // Follow button
            Button {
                visible: userId !== currentUserId
                text: isFollowing ? "已关注" : "关注"
                anchors.horizontalCenter: parent.horizontalCenter
                background: Rectangle {
                    color: isFollowing ? window.surfaceVariantColor : window.primaryColor
                    radius: 20
                }
                contentItem: Text {
                    text: parent.text
                    color: isFollowing ? window.textColor : "white"
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                }
                onClicked: toggleFollow()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: window.dividerColor
        }

        // Posts
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: userPosts.length
            spacing: 8

            delegate: PostCard {
                width: parent ? parent.width - 16 : 300
                anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                postId: userPosts[index].id || ""
                postUserId: userPosts[index].userId || ""
                userName: userPosts[index].userName || ""
                content: userPosts[index].content || ""
                createdAt: userPosts[index].createdAt || ""
                likesCount: userPosts[index].likesCount || 0
                commentsCount: userPosts[index].commentsCount || 0
                liked: userPosts[index].liked || false
                currentUserId: root.currentUserId
            }

            Text {
                anchors.centerIn: parent
                text: "暂无帖子"
                color: window.subtitleColor
                visible: userPosts.length === 0
            }
        }
    }
}
