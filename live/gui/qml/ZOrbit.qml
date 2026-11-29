import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property real ringOpacity: 1

    Rectangle {
        anchors.centerIn: parent
        width: parent.width
        height: parent.height * 0.9
        radius: height / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.p1
        opacity: root.ringOpacity
        rotation: -18
        transform: Scale { yScale: 0.4 }

        NumberAnimation on rotation {
            from: -18
            to: 342
            duration: 12000
            loops: Animation.Infinite
            running: true
        }
    }
}
