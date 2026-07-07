import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: timelineRoot
    color: window.bgColor

    property string currentChannel: "PUBLIC"
    property var posts: []
    property var following: []
    property string currentUserId: ""
    property string expandedPostId: ""
    property var expandedComments: []
    property var commentsMap: ({})

    function loadPosts() {
        console.log("📥 [Timeline] loadPosts called, token:", window.myToken ? "已设置" : "未设置", "channel:", currentChannel)
        var url = window.serverUrl + "/api/timeline?channel=" + currentChannel
        console.log("📡 [Timeline] 请求URL:", url)
        var xhr = new XMLHttpRequest()
        xhr.open("GET", url)
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                console.log("📥 [Timeline] 响应状态:", xhr.status)
                if (xhr.status === 200) {
                    try {
                        var raw = JSON.parse(xhr.responseText)
                        var data = (raw && raw.hasOwnProperty("success")) ? raw.data : raw
                        console.log("📥 [Timeline] 获取到帖子数:", data.length)
                        postList.model = 0
                        posts = data
                        postList.model = posts.length
                    } catch(e) {
                        console.log("❌ [Timeline] 解析响应失败:", e)
                    }
                } else {
                    console.log("❌ [Timeline] 请求失败:", xhr.status, xhr.responseText)
                }
            }
        }
        xhr.send()
    }

    function toggleLike(postId) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", window.serverUrl + "/api/posts/" + postId + "/like")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) loadPosts()
        }
        xhr.send()
    }

    function deletePost(postId) {
        var xhr = new XMLHttpRequest()
        xhr.open("DELETE", window.serverUrl + "/api/posts/" + postId)
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) loadPosts()
        }
        xhr.send()
    }

    function loadComments(postId) {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", window.serverUrl + "/api/posts/" + postId + "/comments")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var raw = JSON.parse(xhr.responseText)
                    var data = (raw && raw.hasOwnProperty("success")) ? raw.data : raw
                    // Update both map and expandedComments for binding
                    var newMap = ({})
                    for (var key in commentsMap) newMap[key] = commentsMap[key]
                    newMap[postId] = data
                    commentsMap = newMap
                    expandedComments = data
                    console.log("📥 评论加载:", postId, "条数:", data.length)
                } catch(e) {
                    console.log("❌ 解析评论失败:", e)
                }
            }
        }
        xhr.send()
    }

    function addComment(postId, content) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", window.serverUrl + "/api/posts/" + postId + "/comments")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                loadComments(postId)
                loadPosts()
            }
        }
        xhr.send(JSON.stringify({"content": content}))
    }

    function loadFollowing() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", window.serverUrl + "/api/following")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var raw = JSON.parse(xhr.responseText)
                    following = (raw && raw.hasOwnProperty("success")) ? raw.data : raw
                } catch(e) {
                    console.log("❌ 解析关注列表失败:", e)
                }
            }
        }
        xhr.send()
    }

    function createPost(content, channel, images, video) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", window.serverUrl + "/api/posts")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                loadPosts()
            }
        }
        xhr.send(JSON.stringify({
            "content": content,
            "channel": channel,
            "images": images || [],
            "video": video || ""
        }))
    }

    onVisibleChanged: {
        if (visible) {
            loadPosts()
            loadFollowing()
        }
    }

    Component.onCompleted: {
        loadFollowing()
        loadPosts()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        FrulinkHeader {
            Layout.fillWidth: true
            title: currentChannel === "PUBLIC" ? "公共频道" : "频道"
            description: "所有人的帖子都在这里"
        }

        ChannelSwitcher {
            Layout.fillWidth: true
            currentChannel: timelineRoot.currentChannel
            channels: timelineRoot.following
            onChannelChanged: function(ch) {
                currentChannel = ch
                expandedPostId = ""
                commentsMap = {}
                loadPosts()
            }
        }

        ListView {
            id: postList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: posts.length

            delegate: Column {
                width: postList.width

                PostCard {
                    width: parent.width
                    postId: posts[index].id || ""
                    postUserId: posts[index].userId || ""
                    userName: posts[index].userName || ""
                    userAvatar: posts[index].avatar || ""
                    content: posts[index].content || ""
                    createdAt: posts[index].createdAt || ""
                    likesCount: posts[index].likesCount || 0
                    commentsCount: posts[index].commentsCount || 0
                    liked: posts[index].liked || false
                    currentUserId: timelineRoot.currentUserId
                    images: posts[index].images || []
                    video: posts[index].video || ""
                    serverUrl: window.serverUrl

                    onLikeClicked: function(pid) { toggleLike(pid) }
                    onCommentClicked: function(pid) {
                        if (expandedPostId === pid) {
                            expandedPostId = ""
                        } else {
                            expandedPostId = pid
                            loadComments(pid)
                        }
                    }
                    onDeleteClicked: function(pid) { deletePost(pid) }
                    onUserClicked: function(uid) {
                        userProfilePage.userId = uid
                        userProfilePage.loadUserInfo()
                        userProfilePage.loadUserPosts()
                        userProfilePage.visible = true
                    }
                }

                CommentSection {
                    visible: expandedPostId === (posts[index].id || "")
                    width: parent.width
                    postId: posts[index].id || ""
                    comments: expandedPostId === (posts[index].id || "") ? expandedComments : []
                    onAddComment: function(pid, content) {
                        timelineRoot.addComment(pid, content)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                text: "暂无帖子\n发布第一条帖子吧！"
                color: window.subtitleColor
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
                visible: postList.count === 0
            }
        }
    }

    // FAB
    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 20
        width: 56; height: 56; radius: 28
        color: window.primaryColor
        z: 10

        Text {
            anchors.centerIn: parent
            text: "+"
            font.pixelSize: 28
            color: "white"
            font.bold: true
        }

        MouseArea {
            anchors.fill: parent
            onClicked: postEditor.visible = true
        }
    }

    PostEditor {
        id: postEditor
        anchors.fill: parent
        visible: false
        z: 20
        onPostSubmitted: function(content, ch, imgs, vid) {
            createPost(content, ch, imgs, vid)
            visible = false
        }
        onCancelled: visible = false
    }

    UserProfilePage {
        id: userProfilePage
        anchors.fill: parent
        visible: false
        userId: ""
        serverUrl: window.serverUrl
        currentUserId: timelineRoot.currentUserId
        onBack: visible = false
    }
}
