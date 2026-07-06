import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    color: "transparent"
    height: images.length > 0 ? gridHeight : 0
    visible: images.length > 0

    property var images: []
    property string serverUrl: ""
    property int gridHeight: {
        if (images.length === 0) return 0
        if (images.length === 1) return 200
        if (images.length === 2) return 100
        return 200 // 3+ images: 2 rows
    }

    Flow {
        anchors.fill: parent
        spacing: 4

        Repeater {
            model: root.images
            Rectangle {
                width: root.images.length === 1 ? root.width
                    : root.images.length === 2 ? (root.width - 4) / 2
                    : (root.width - 8) / 3
                height: root.images.length <= 2 ? 98 : 98
                radius: 8
                clip: true

                Image {
                    anchors.fill: parent
                    source: {
                        var url = modelData
                        // If it's a server URL (starts with /uploads/), prepend serverUrl
                        if (url.indexOf("/uploads/") === 0) {
                            return root.serverUrl + url
                        }
                        // If it's already a full HTTP URL, use as-is
                        if (url.indexOf("http") === 0) {
                            return url
                        }
                        // If it's a file:/// URL, use as-is (local preview)
                        if (url.indexOf("file:///") === 0) {
                            return url
                        }
                        // Fallback: treat as server path
                        return root.serverUrl + url
                    }
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true

                    // Loading indicator
                    Rectangle {
                        anchors.fill: parent
                        color: "#f0f0f0"
                        visible: parent.status === Image.Loading
                        Text {
                            anchors.centerIn: parent
                            text: "⏳"
                            font.pixelSize: 20
                        }
                    }

                    // Error indicator
                    Rectangle {
                        anchors.fill: parent
                        color: "#f0f0f0"
                        visible: parent.status === Image.Error
                        Text {
                            anchors.centerIn: parent
                            text: "❌"
                            font.pixelSize: 20
                        }
                    }
                }
            }
        }
    }
}
