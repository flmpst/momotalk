import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    modal: true
    width: 340
    height: cardColumn.implicitHeight + 60

    x: (parent.width - width) / 2
    y: (parent.height - height) / 2

    background: Rectangle {
        radius: 12
        color: window.surfaceColor
        border.color: window.primaryColor
    }

    property string _userId: ""
    property var _userInfo: ({})
    property bool _isFollowing: false

    function open(uid) {
        _userId = uid;
        _load();
        root.open();
    }

    function _load() {
        var xhr = new XMLHttpRequest();
        xhr.open("GET", window.serverUrl + "/api/users/" + _userId);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var raw = JSON.parse(xhr.responseText);
                    _userInfo = (raw && raw.hasOwnProperty("success")) ? raw.data : raw;
                    _isFollowing = _userInfo.isFollowing === true;
                } catch(e) {
                    console.log("UserCard: parse error", e);
                }
            }
        };
        xhr.send();
    }

    function _toggleFollow() {
        var method = _isFollowing ? "DELETE" : "POST";
        var url = _isFollowing
            ? window.serverUrl + "/api/follow/" + _userId
            : window.serverUrl + "/api/follow";
        var xhr = new XMLHttpRequest();
        xhr.open(method, url);
        xhr.setRequestHeader("Authorization", "Bearer " + window.myToken);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200)
                _isFollowing = !_isFollowing;
        };
        if (!_isFollowing)
            xhr.send(JSON.stringify({"followingId": _userId}));
        else
            xhr.send();
    }

    contentItem: ColumnLayout {
        id: cardColumn
        spacing: 12
        Layout.fillWidth: true

            Rectangle {
                Layout.alignment: Qt.AlignRight
                width: 28; height: 28; radius: 14
                color: window.subtitleColor
                opacity: 0.3
                Text {
                    text: "✕"
                    anchors.centerIn: parent
                    color: window.textColor
                    font.pixelSize: 16
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: parent.opacity = 0.6
                    onExited: parent.opacity = 0.3
                    onClicked: root.close()
                }
            }

        Item { width: 1; height: 1 }

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            width: 72; height: 72; radius: 36
            color: window.textSecondaryColor
            Text {
                text: (_userInfo.name || "?")[0].toUpperCase()
                anchors.centerIn: parent
                color: window.surfaceColor
                font.pixelSize: 32; font.bold: true
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6
            Text {
                text: _userInfo.name || ""
                color: window.textColor
                font.pixelSize: 18; font.bold: true
            }
            Rectangle {
                width: 10; height: 10; radius: 5
                color: _userInfo.online ? "#52C41A" : window.subtitleColor
                anchors.verticalCenter: parent.verticalCenter
                visible: _userInfo.online !== undefined
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: _userInfo.bio || ""
            color: window.subtitleColor
            font.pixelSize: 13
            visible: text !== ""
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6
            Rectangle {
                visible: _userInfo.role === "admin"
                color: "#D97706"
                radius: 10
                padding: 6; topPadding: 2; bottomPadding: 2
                Text {
                    text: "管理员"
                    color: "white"
                    font.pixelSize: 11; font.bold: true
                }
            }
        }

        Item { width: 1; height: 10 }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            Button {
                text: "发消息"
                highlighted: true
                onClicked: {
                    root.close();
                    func.openChat(_userId, _userInfo.name || "", "PRIVATE");
                }
            }
            Button {
                text: _isFollowing ? "已关注" : "关注"
                onClicked: _toggleFollow()
            }
        }

        Item { width: 1; height: 8 }
    }
}
