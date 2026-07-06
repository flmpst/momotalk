import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    height: 80
    color: window.surfaceColor

    property string title: "公共频道"
    property string description: "所有人的帖子都在这里"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            spacing: 8

            // Status badge
            Rectangle {
                Layout.preferredWidth: 70
                Layout.preferredHeight: 24
                radius: 12
                color: window.darkMode ? "#1A3A1A" : "#E8F5E9"

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: window.darkMode ? "#60ADE6" : "#4CAF50"
                    }
                    Text {
                        text: "运营中"
                        font.pixelSize: 11
                        color: window.darkMode ? "#60ADE6" : "#4CAF50"
                        font.bold: true
                    }
                }
            }

            Text {
                text: root.title
                font.pixelSize: 18
                font.bold: true
                color: window.textColor
                Layout.fillWidth: true
            }
        }

        Text {
            text: root.description
            font.pixelSize: 13
            color: window.textSecondaryColor
            wrapMode: Text.Wrap
        }
    }
}
