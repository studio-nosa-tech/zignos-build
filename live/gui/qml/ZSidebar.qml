import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    id: root
    property var steps: []
    property int current: 0
    property string releaseName: ""
    property string versionId: ""

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0b0820" }
            GradientStop { position: 1.0; color: "#05040a" }
        }
    }

    Rectangle {
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: Theme.ln
    }

    ZLogo {
        id: logo
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 20
        markSize: 100
        wordmark: true
    }

    Column {
        anchors.top: logo.bottom
        anchors.topMargin: 18
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 0

        Repeater {
            model: root.steps
            delegate: Item {
                width: parent.width
                height: 34

                Rectangle {
                    visible: index !== root.steps.length - 1
                    x: 5
                    y: 20
                    width: 1
                    height: parent.height - 6
                    color: Theme.ln
                }

                Rectangle {
                    visible: index === root.current
                    x: 1
                    y: 9
                    width: 17
                    height: 17
                    rotation: 45
                    color: Theme.p1
                    opacity: 0.22
                }

                Rectangle {
                    x: 5
                    y: 13
                    width: 9
                    height: 9
                    rotation: 45
                    color: index < root.current ? Theme.p3
                           : index === root.current ? Theme.p2 : "transparent"
                    border.width: index > root.current ? 1 : 0
                    border.color: Theme.mut
                }

                Text {
                    x: 30
                    width: parent.width - 30
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.title
                    color: index === root.current ? "#ffffff"
                           : index < root.current ? Theme.tx : Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 13
                    font.bold: index === root.current
                    elide: Text.ElideRight
                }
            }
        }
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.bottomMargin: 18
        spacing: 3

        Text {
            width: parent.width
            text: root.releaseName
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: "GUI installer · " + root.versionId
            color: Theme.mut
            font.family: Theme.mono
            font.pixelSize: 9
            elide: Text.ElideRight
        }
    }
}
