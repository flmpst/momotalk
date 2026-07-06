import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    width: 500
    height: 400
    modal: true
    title: "我的设备"

    property var window: null

    property var sessions: []
    property bool loading: true

    onVisibleChanged: {
        if (visible) loadSessions();
    }

    function loadSessions() {
        loading = true;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/sessions");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var resp = JSON.parse(xhr.responseText);
                    root.sessions = resp.success ? resp.data : resp;
                } catch(e) {}
                loading = false;
            }
        };
        xhr.send();
    }

    function kickSession(sessionId) {
        var xhr = new XMLHttpRequest();
        xhr.open("DELETE", window.serverUrl + "/api/sessions/" + sessionId);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                loadSessions();
            }
        };
        xhr.send();
    }

    contentItem: ColumnLayout {
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            color: window.primaryColor

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 8
                spacing: 8
                Text { text: "📱"; font.pixelSize: 20; color: "white" }
                Text { text: "我的设备"; color: "white"; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                Button {
                    text: "✕"; flat: true
                    onClicked: root.close()
                    contentItem: Text { text: "✕"; color: "white"; font.pixelSize: 16 }
                    background: Rectangle { color: "transparent" }
                }
            }
        }

        Item { Layout.preferredHeight: 8 }

        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            model: loading ? 0 : root.sessions.length

            delegate: Rectangle {
                width: parent.width; height: 60
                color: "transparent"
                Rectangle {
                    anchors.fill: parent; anchors.margins: 4
                    radius: 8; color: window.surfaceColor

                    RowLayout {
                        anchors.fill: parent; anchors.margins: 12
                        spacing: 10
                        Text { text: "💻"; font.pixelSize: 20 }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: "设备: " + (root.sessions[index] ? root.sessions[index].device || "unknown" : "")
                                color: window.textColor; font.pixelSize: 13; font.bold: true
                            }
                            Text {
                                text: "IP: " + (root.sessions[index] ? root.sessions[index].remoteAddr || "" : "")
                                color: window.textSecondaryColor; font.pixelSize: 11
                            }
                        }
                        Button {
                            text: "踢下线"
                            onClicked: root.kickSession(root.sessions[index].id)
                            contentItem: Text { text: "踢下线"; color: "#f44336"; font.pixelSize: 12 }
                            background: Rectangle {
                                radius: 6; color: Qt.rgba(1,0,0,0.1)
                                border.color: "#f44336"; border.width: 1
                            }
                        }
                    }
                }
            }

            Text {
                visible: !loading && root.sessions.length === 0
                text: "暂无在线设备"
                anchors.centerIn: parent
                color: window.textSecondaryColor
            }

            BusyIndicator {
                visible: loading
                anchors.centerIn: parent
            }
        }
    }
}
