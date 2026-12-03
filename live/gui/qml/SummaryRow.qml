import QtQuick
import "Theme.js" as Theme

Item {
    id: row
    property string label: ""
    property string value: ""
    width: parent ? parent.width : 0
    height: visible ? 26 : 0

    Text {
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: 128
        text: row.label
        color: Theme.mut
        font.family: Theme.sans
        font.pixelSize: 12
    }

    Text {
        x: 138
        width: row.width - 138
        anchors.verticalCenter: parent.verticalCenter
        text: row.value
        color: Theme.tx
        font.family: Theme.sans
        font.pixelSize: 12
        elide: Text.ElideRight
    }
}
