import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property bool opened: false
    signal exitRequested()

    visible: opacity > 0
    opacity: opened ? 1 : 0
    z: 100
    Behavior on opacity { NumberAnimation { duration: 150 } }

    Rectangle {
        anchors.fill: parent
        color: "#b005040a"
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.opened = false
    }

    Rectangle {
        width: 420
        height: 190
        anchors.centerIn: parent
        color: "#0b0820"
        border.width: 1
        border.color: Theme.p2

        Column {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 10

            Text {
                text: backend.tr("インストールを中止しますか？")
                color: Theme.tx
                font.family: Theme.sans
                font.pixelSize: 16
                font.bold: true
            }
            Text {
                width: parent.width
                text: backend.tr("ここまでの設定は失われます。ディスクにはまだ何も書き込まれていません。")
                color: Theme.mut
                font.family: Theme.sans
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }
            Item { width: 1; height: 12 }
            Row {
                anchors.right: parent.right
                spacing: 10

                ZButton {
                    text: backend.tr("続ける")
                    onClicked: root.opened = false
                }
                ZButton {
                    text: backend.tr("終了")
                    primary: true
                    onClicked: {
                        root.opened = false;
                        root.exitRequested();
                    }
                }
            }
        }
    }
}
