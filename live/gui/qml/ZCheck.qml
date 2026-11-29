import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property bool checked: false
    property string text: ""
    signal toggled()

    implicitHeight: Math.max(20, label.implicitHeight)
    width: parent ? parent.width : 300

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Rectangle {
            id: box
            width: 16
            height: 16
            color: root.checked ? "#5c7c6cff" : Theme.fieldBg
            border.width: 1
            border.color: root.checked ? Theme.p2 : Theme.ln

            Text {
                anchors.centerIn: parent
                visible: root.checked
                text: "\u2713"
                color: "#ffffff"
                font.family: Theme.sans
                font.pixelSize: 11
            }
        }

        Text {
            id: label
            width: root.width - box.width - 8
            text: root.text
            color: Theme.tx
            font.family: Theme.sans
            font.pixelSize: 12
            wrapMode: Text.WordWrap
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
