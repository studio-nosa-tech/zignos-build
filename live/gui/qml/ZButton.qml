import QtQuick
import QtQuick.Shapes
import "Theme.js" as Theme

Item {
    id: root
    property string text: ""
    property bool primary: false
    signal clicked()

    implicitWidth: Math.max(96, label.implicitWidth + 56)
    implicitHeight: 38
    opacity: enabled ? 1.0 : 0.35

    Shape {
        anchors.fill: parent
        ShapePath {
            strokeWidth: 0
            fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: root.width
                y2: root.height
                GradientStop {
                    position: 0.0
                    color: root.primary ? Theme.p1 : "#337c6cff"
                }
                GradientStop {
                    position: 1.0
                    color: root.primary ? Theme.p3 : "#337c6cff"
                }
            }
            PathSvg {
                path: "M12 0 L" + root.width + " 0 L" + (root.width - 12) + " "
                      + root.height + " L0 " + root.height + " Z"
            }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: "#ffffff"
        font.family: Theme.sans
        font.pixelSize: 13
        font.bold: true
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
        onEntered: root.opacity = root.enabled ? 0.88 : 0.35
        onExited: root.opacity = root.enabled ? 1.0 : 0.35
    }
}
