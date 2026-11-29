import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property string title: ""
    property string subtitle: ""
    property string tag: ""
    property bool selected: false
    property bool locked: false
    signal clicked()

    implicitHeight: 62
    opacity: locked ? 0.42 : 1.0

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: root.selected ? "#5c7c6cff" : Theme.card
            }
            GradientStop {
                position: 1.0
                color: root.selected ? "#b3161130" : Theme.card
            }
        }
        border.width: 1
        border.color: root.selected ? Theme.p2 : Theme.ln
    }

    Rectangle {
        visible: root.selected
        width: 3
        height: parent.height
        color: Theme.p2
    }

    Column {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - (root.tag.length > 0 ? 76 : 28)
        spacing: 2

        Text {
            width: parent.width
            text: root.title
            color: Theme.tx
            font.family: Theme.sans
            font.pixelSize: 13
            font.bold: true
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.subtitle
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    Text {
        visible: root.tag.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.top: parent.top
        anchors.topMargin: 8
        text: root.tag
        color: Theme.mut
        font.family: Theme.sans
        font.pixelSize: 9
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.locked
        hoverEnabled: true
        cursorShape: root.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
