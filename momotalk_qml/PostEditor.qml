import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore

Rectangle {
    id: root
    anchors.fill: parent
    color: window.bgColor

    signal postSubmitted(string content, string channel, var images, string video)
    signal cancelled()

    property string channel: "PUBLIC"
    property var selectedImages: []
    property string selectedVideo: ""
    property var uploadedUrls: []

    FileDialog {
        id: imageDialog
        title: "选择图片"
        nameFilters: ["图片文件 (*.png *.jpg *.jpeg *.gif)", "所有文件 (*)"]
        onAccepted: {
            var paths = []
            for (var i = 0; i < selectedFiles.length; i++) {
                paths.push(selectedFiles[i].toString())
            }
            selectedImages = paths
        }
    }

    FileDialog {
        id: videoDialog
        title: "选择视频"
        nameFilters: ["视频文件 (*.mp4 *.mov *.avi)", "所有文件 (*)"]
        onAccepted: {
            selectedVideo = selectedFiles[0].toString()
        }
    }

    property var _pendingCallbacks: []
    property var _uploadResults: []

    Connections {
        target: fileUploader
        function onUploadSuccess(url, mime, name) {
            console.log("📎 [Timeline上传] 成功:", url)
            _uploadResults.push(url)
            if (_pendingCallbacks.length > 0) {
                var cb = _pendingCallbacks.shift()
                cb(url)
            }
        }
        function onUploadFailed(error) {
            console.error("📎 [Timeline上传] 失败:", error)
            _uploadResults.push("")
            if (_pendingCallbacks.length > 0) {
                var cb = _pendingCallbacks.shift()
                cb("")
            }
        }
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
                anchors.margins: 0

                Button {
                    text: "✕"
                    flat: true
                    contentItem: Text { text: parent.text; color: "white"; font.pixelSize: 18 }
                    onClicked: root.cancelled()
                }

                Text {
                    text: "发布到" + (root.channel === "public" ? "公共频道" : "频道")
                    color: "white"
                    font.bold: true
                    font.pixelSize: 16
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }

                Button {
                    text: "发布"
                    flat: true
                    enabled: textEdit.text.length > 0 || root.selectedImages.length > 0 || root.selectedVideo !== ""
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? "white" : Qt.rgba(1, 1, 1, 0.5)
                        font.bold: true
                    }
                    onClicked: {
                        var imagesToUpload = root.selectedImages.slice()
                        var videoToUpload = root.selectedVideo
                        var uploadedImages = []
                        var uploadedVideo = ""
                        var pending = imagesToUpload.length + (videoToUpload !== "" ? 1 : 0)

                        if (pending === 0) {
                            root.postSubmitted(textEdit.text.trim(), root.channel, [], "")
                            root.visible = false
                            return
                        }

                        root._pendingCallbacks = []
                        root._uploadResults = []

                        for (var i = 0; i < imagesToUpload.length; i++) {
                            root._pendingCallbacks.push(function(url) {
                                if (url) uploadedImages.push(url)
                                pending--
                                if (pending === 0) {
                                    root.postSubmitted(textEdit.text.trim(), root.channel, uploadedImages, uploadedVideo)
                                    root.visible = false
                                }
                            })
                            fileUploader.upload(imagesToUpload[i], window.serverUrl, window.myToken)
                        }

                        if (videoToUpload !== "") {
                            root._pendingCallbacks.push(function(url) {
                                uploadedVideo = url
                                pending--
                                if (pending === 0) {
                                    root.postSubmitted(textEdit.text.trim(), root.channel, uploadedImages, uploadedVideo)
                                    root.visible = false
                                }
                            })
                            fileUploader.upload(videoToUpload, window.serverUrl, window.myToken)
                        }
                    }
                }
            }
        }

        // Channel selector
        Row {
            Layout.fillWidth: true
            Layout.margins: 12
            spacing: 8

            Rectangle {
                width: 80; height: 30; radius: 15
                color: root.channel === "public" ? window.primaryColor : window.surfaceVariantColor
                border.color: window.dividerColor
                Text {
                    anchors.centerIn: parent
                    text: "公共频道"
                    font.pixelSize: 12
                    color: root.channel === "public" ? "white" : window.textColor
                }
                MouseArea { anchors.fill: parent; onClicked: root.channel = "public" }
            }

            Rectangle {
                width: 80; height: 30; radius: 15
                color: root.channel === "friends" ? window.primaryColor : window.surfaceVariantColor
                border.color: window.dividerColor
                Text {
                    anchors.centerIn: parent
                    text: "好友频道"
                    font.pixelSize: 12
                    color: root.channel === "friends" ? "white" : window.textColor
                }
                MouseArea { anchors.fill: parent; onClicked: root.channel = "friends" }
            }
        }

        // Selected media preview
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.selectedImages.length > 0 || root.selectedVideo !== "" ? 80 : 0
            visible: root.selectedImages.length > 0 || root.selectedVideo !== ""
            color: "transparent"

            ListView {
                anchors.fill: parent
                anchors.margins: 12
                orientation: ListView.Horizontal
                spacing: 8

                model: root.selectedImages.length + (root.selectedVideo !== "" ? 1 : 0)

                delegate: Rectangle {
                    width: 80; height: 80; radius: 8
                    color: window.surfaceVariantColor

                    // Show thumbnail for images, icon for video
                    Image {
                        anchors.fill: parent
                        anchors.margins: 2
                        source: index < root.selectedImages.length ? root.selectedImages[index] : ""
                        fillMode: Image.PreserveAspectCrop
                        visible: index < root.selectedImages.length
                    }
                    Text {
                        anchors.centerIn: parent
                        text: index < root.selectedImages.length ? "📷" : "🎬"
                        font.pixelSize: 24
                        visible: index >= root.selectedImages.length
                    }

                    // Remove button
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        width: 20; height: 20; radius: 10
                        color: Qt.rgba(0, 0, 0, 0.5)

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "white"
                            font.pixelSize: 14
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (index < root.selectedImages.length) {
                                    var imgs = root.selectedImages
                                    imgs.splice(index, 1)
                                    root.selectedImages = imgs
                                } else {
                                    root.selectedVideo = ""
                                }
                            }
                        }
                    }
                }
            }
        }

        // Input
        Flickable {
            id: flickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 12
            contentHeight: textEdit.paintedHeight
            clip: true
            interactive: contentHeight > height
            flickableDirection: Flickable.VerticalFlick

            function ensureVisible(r) {
                if (contentX >= r.x) contentX = r.x
                else if (contentX + width <= r.x + r.width) contentX = r.x + r.width - width
                if (contentY >= r.y) contentY = r.y
                else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height
            }

            Rectangle {
                width: flickable.width
                height: Math.max(flickable.height, textEdit.paintedHeight + 24)
                color: window.surfaceColor
                radius: 8
                border.color: textEdit.activeFocus ? window.primaryColor : window.dividerColor
                border.width: 1

                TextEdit {
                    id: textEdit
                    anchors.fill: parent
                    anchors.margins: 12
                    wrapMode: TextEdit.Wrap
                    font.pixelSize: 16
                    color: window.textColor
                    selectByMouse: true
                    onCursorRectangleChanged: flickable.ensureVisible(cursorRectangle)
                }

                Text {
                    text: "分享你的想法..."
                    font.pixelSize: 16
                    color: window.subtitleColor
                    visible: textEdit.text.length === 0 && !textEdit.activeFocus
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.top: parent.top
                    anchors.topMargin: 12
                }
            }
        }

        // Bottom toolbar
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 12

            Rectangle {
                width: 40; height: 40; radius: 20
                color: window.surfaceVariantColor
                Text {
                    anchors.centerIn: parent
                    text: "📷"
                    font.pixelSize: 20
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: imageDialog.open()
                }
            }

            Rectangle {
                width: 40; height: 40; radius: 20
                color: window.surfaceVariantColor
                Text {
                    anchors.centerIn: parent
                    text: "🎬"
                    font.pixelSize: 20
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: videoDialog.open()
                }
            }
        }
    }
}
