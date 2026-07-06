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

    ListView {
        anchors.fill: parent
        anchors.margins: 8
        orientation: ListView.Horizontal
        spacing: 8
        clip: true

        model: ListModel {
            ListElement { id_: "public"; name: "全部"; avatar: "" }
        }

        Component.onCompleted: {
            // Add user channels from parent
        }

        delegate: Item {
            width: 60
            height: 72

            Column {
                anchors.centerIn: parent
                spacing: 4

                Rectangle {
                    width: 50; height: 50; radius: 25
                    border.color: root.currentChannel === model.id_
                        ? window.primaryColor : "transparent"
                    border.width: root.currentChannel === model.id_ ? 2 : 0

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 23
                        color: window.surfaceVariantColor

                        Text {
                            anchors.centerIn: parent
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
                }

                Rectangle {
                    width: 4; height: 4; radius: 2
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
