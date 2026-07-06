import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    width: 650
    height: 500
    modal: true
    title: "管理员面板"

    property var window: null
    property var func: null

    property var users: []
    property var sessions: []
    property int currentTab: 0

    onVisibleChanged: {
        if (visible) {
            loadUsers();
            loadSessions();
        }
    }

    function apiGet(path, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + path);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var resp = JSON.parse(xhr.responseText);
                        callback(resp.success ? resp.data : resp);
                    } catch(e) { callback(null); }
                } else { callback(null); }
            }
        };
        xhr.send();
    }

    function apiPut(path, body, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("PUT", window.serverUrl + path);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (callback) callback(xhr.status === 200);
            }
        };
        xhr.send(body ? JSON.stringify(body) : "");
    }

    function apiDelete(path, callback) {
        var xhr = new XMLHttpRequest();
        xhr.open("DELETE", window.serverUrl + path);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (callback) callback(xhr.status === 200);
            }
        };
        xhr.send();
    }

    function loadUsers() {
        apiGet("/api/admin/users", function(data) {
            if (data) root.users = data;
        });
    }

    function loadSessions() {
        apiGet("/api/admin/sessions", function(data) {
            if (data) root.sessions = data;
        });
    }

    function changeRole(userId, role) {
        apiPut("/api/admin/users/" + userId + "/role", {role: role}, function(ok) {
            if (ok) loadUsers();
        });
    }

    function banUser(userId, duration) {
        var body = duration ? {duration: duration} : {};
        apiPut("/api/admin/users/" + userId + "/ban", body, function(ok) {
            if (ok) { loadUsers(); loadSessions(); }
        });
    }

    function unbanUser(userId) {
        apiPut("/api/admin/users/" + userId + "/unban", null, function(ok) {
            if (ok) loadUsers();
        });
    }

    function kickSession(sessionId) {
        apiDelete("/api/admin/sessions/" + sessionId, function() {
            loadSessions();
        });
    }

    contentItem: ColumnLayout {
        spacing: 0

        // Tab bar
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.currentTab === 0 ? window.primaryColor : window.surfaceVariantColor
                Text {
                    anchors.centerIn: parent
                    text: "用户管理"
                    color: root.currentTab === 0 ? "white" : window.textColor
                    font.bold: root.currentTab === 0
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.currentTab = 0
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.currentTab === 1 ? window.primaryColor : window.surfaceVariantColor
                Text {
                    anchors.centerIn: parent
                    text: "在线会话"
                    color: root.currentTab === 1 ? "white" : window.textColor
                    font.bold: root.currentTab === 1
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.currentTab = 1
                }
            }
        }

        // Tab content
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.currentTab

            // Tab 0: User list
            ListView {
                clip: true
                spacing: 4
                model: root.users
                delegate: Rectangle {
                    width: parent.width
                    height: 60
                    color: window.surfaceColor
                    border.color: window.dividerColor
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 10

                        Rectangle {
                            width: 36; height: 36; radius: 18
                            color: modelData.role === "admin" ? "#FF8F00" : window.primaryColor
                            Text {
                                anchors.centerIn: parent
                                text: (modelData.name || "?")[0]
                                color: "white"
                                font.bold: true
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            RowLayout {
                                spacing: 6
                                Text {
                                    text: modelData.name || ""
                                    color: window.textColor
                                    font.bold: true
                                }
                                Rectangle {
                                    visible: modelData.role === "admin"
                                    width: adminT.text + 10; height: 16; radius: 8
                                    color: "#FF8F00"
                                    Text { id: adminT; text: "管理"; color: "white"; font.pixelSize: 10; anchors.centerIn: parent; font.bold: true }
                                }
                                Rectangle {
                                    visible: modelData.banned === true
                                    width: banT.text + 10; height: 16; radius: 8
                                    color: "#D32F2F"
                                    Text { id: banT; text: "封禁"; color: "white"; font.pixelSize: 10; anchors.centerIn: parent; font.bold: true }
                                }
                            }
                            Text {
                                text: "ID: " + (modelData.friendCode || "")
                                color: window.subtitleColor
                                font.pixelSize: 11
                            }
                        }

                        // Action buttons
                        Item { Layout.fillWidth: true }

                        // Ban / Unban
                        if (modelData.id !== window.myUserId) {
                            if (modelData.banned !== true) {
                                Button {
                                    text: "封禁"
                                    background: Rectangle { color: "#D32F2F"; radius: 4 }
                                    contentItem: Text { text: "封禁"; color: "white"; font.pixelSize: 12 }
                                    onClicked: {
                                        banDurationPopup.userId = modelData.id;
                                        banDurationPopup.open();
                                    }
                                }
                            } else {
                                Button {
                                    text: "解封"
                                    background: Rectangle { color: "#388E3C"; radius: 4 }
                                    contentItem: Text { text: "解封"; color: "white"; font.pixelSize: 12 }
                                    onClicked: root.unbanUser(modelData.id)
                                }
                            }
                        }

                        // Role change
                        if (modelData.id !== window.myUserId) {
                            Button {
                                text: modelData.role === "admin" ? "取消管理" : "设为管理"
                                background: Rectangle { color: window.surfaceVariantColor; radius: 4 }
                                contentItem: Text {
                                    text: modelData.role === "admin" ? "取消管理" : "设为管理"
                                    color: window.textColor; font.pixelSize: 12
                                }
                                onClicked: {
                                    var newRole = modelData.role === "admin" ? "user" : "admin";
                                    root.changeRole(modelData.id, newRole);
                                }
                            }
                        }
                    }
                }
            }

            // Tab 1: Session list
            ListView {
                clip: true
                spacing: 4
                model: root.sessions
                delegate: Rectangle {
                    width: parent.width
                    height: 50
                    color: window.surfaceColor
                    border.color: window.dividerColor
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 10

                        Text { text: "📱"; font.pixelSize: 20 }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text { text: "用户: " + (modelData.userId || ""); color: window.textColor }
                            Text {
                                text: "设备: " + (modelData.device || "unknown") + " | IP: " + (modelData.remoteAddr || "")
                                color: window.subtitleColor; font.pixelSize: 11
                            }
                        }

                        Button {
                            text: "踢下线"
                            background: Rectangle { color: "#D32F2F"; radius: 4 }
                            contentItem: Text { text: "踢下线"; color: "white"; font.pixelSize: 12 }
                            onClicked: root.kickSession(modelData.id)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "暂无在线会话"
                    color: window.subtitleColor
                    visible: root.sessions.length === 0
                }
            }
        }
    }

    // Ban duration popup
    Popup {
        id: banDurationPopup
        property string userId: ""
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        width: 200
        modal: true

        ColumnLayout {
            spacing: 8
            Button { text: "1 小时"; Layout.fillWidth: true; onClicked: { root.banUser(banDurationPopup.userId, "1h"); banDurationPopup.close(); } }
            Button { text: "24 小时"; Layout.fillWidth: true; onClicked: { root.banUser(banDurationPopup.userId, "24h"); banDurationPopup.close(); } }
            Button { text: "7 天"; Layout.fillWidth: true; onClicked: { root.banUser(banDurationPopup.userId, "7d"); banDurationPopup.close(); } }
            Button { text: "30 天"; Layout.fillWidth: true; onClicked: { root.banUser(banDurationPopup.userId, "30d"); banDurationPopup.close(); } }
            Button { text: "永久封禁"; Layout.fillWidth: true; onClicked: { root.banUser(banDurationPopup.userId); banDurationPopup.close(); } }
            Button { text: "取消"; Layout.fillWidth: true; onClicked: banDurationPopup.close() }
        }
    }
}
