import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    height: 80
    color: window.surfaceColor

    property string currentChannel: "public"
    property var channels: []
    signal channelChanged(string channel)

    function _rebuildChannels() {
        channelModel.clear()
        channelModel.append({id_: "public", name: "全部", avatar: ""})
        for (var i = 0; i < root.channels.length; i++) {
            var ch = root.channels[i]
            channelModel.append({
                id_: ch.userId || ch.id_,
                name: ch.userName || ch.name,
                avatar: ch.avatar || ""
            })
        }
    }

    onChannelsChanged: _rebuildChannels()
    Component.onCompleted: _rebuildChannels()

    ListView {
        id: channelList
        anchors.fill: parent
        anchors.margins: 8
        orientation: ListView.Horizontal
        spacing: 8
        clip: true

        model: ListModel {
            id: channelModel
            ListElement { id_: "public"; name: "全部"; avatar: "" }
        }

        delegate: Item {
            width: 56
            height: 62

            Column {
                anchors.centerIn: parent
                spacing: 2

                Rectangle {
                    width: 40; height: 40; radius: 20
                    border.color: root.currentChannel === model.id_
                        ? window.primaryColor : "transparent"
                    border.width: root.currentChannel === model.id_ ? 2 : 0

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 18
                        color: model.avatar && model.avatar !== ""
                            ? "transparent" : window.surfaceVariantColor

                        Image {
                            anchors.fill: parent
                            visible: model.avatar && model.avatar !== ""
                            source: model.avatar
                            fillMode: Image.PreserveAspectCrop
                            clip: true
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: 36; height: 36; radius: 18
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !(model.avatar && model.avatar !== "")
                            text: model.name[0] || "?"
                            color: window.textColor
                            font.bold: true
                        }
                    }
                }

                Text {
                    text: model.name
                    font.pixelSize: 10
                    color: root.currentChannel === model.id_
                        ? window.primaryColor : window.subtitleColor
                    font.bold: root.currentChannel === model.id_
                    anchors.horizontalCenter: parent.horizontalCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    width: 3; height: 3; radius: 1.5
                    color: window.primaryColor
                    visible: root.currentChannel === model.id_
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.channelChanged(model.id_)
            }
        }
    }
}
