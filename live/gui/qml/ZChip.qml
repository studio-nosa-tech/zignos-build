import QtQuick
import "Theme.js" as Theme

Rectangle {
    id: root
    property string text: ""
    property bool on: true
    property bool interactive: true
    signal toggled()

    implicitWidth: label.implicitWidth + 24
    implicitHeight: 26
    color: root.on ? "#5c7c6cff" : Theme.card
    border.width: 1
    border.color: root.on ? Theme.p2 : Theme.ln

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.on ? "#ffffff" : Theme.mut
        font.family: Theme.sans
        font.pixelSize: 11
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            root.on = !root.on;
            root.toggled();
        }
    }
}
