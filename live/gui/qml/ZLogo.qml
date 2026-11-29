import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property real markSize: 120
    property bool wordmark: true
    property color wordColor: Theme.tx
    implicitWidth: markSize
    implicitHeight: mark.width * 576 / 891 + (wordmark ? 22 : 0)

    Image {
        id: mark
        width: root.markSize
        height: width * 576 / 891
        anchors.horizontalCenter: parent.horizontalCenter
        source: "qrc:/assets/logo.png"
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: false
    }

    Text {
        visible: root.wordmark
        anchors.top: mark.bottom
        anchors.topMargin: 2
        anchors.horizontalCenter: parent.horizontalCenter
        text: "ZIGNOS"
        color: root.wordColor
        font.family: Theme.brand
        font.pixelSize: 10
        font.letterSpacing: 7
    }
}
