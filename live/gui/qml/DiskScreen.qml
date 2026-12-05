import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app
    readonly property int diskRows: Math.ceil(backend.disks.length / 2)

    Column {
        width: parent.width
        spacing: 0

        Text {
            text: backend.tr("インストール先")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
            bottomPadding: 8
        }

        Grid {
            id: diskGrid
            width: parent.width
            columns: 2
            spacing: 10
            height: root.diskRows * 72

            Repeater {
                model: backend.disks
                delegate: ZCard {
                    width: (diskGrid.width - 10) / 2
                    height: 62
                    title: modelData.dev
                    subtitle: modelData.detail
                    selected: root.app.disk === modelData.dev
                    onClicked: root.app.disk = modelData.dev
                }
            }
        }

        Text {
            visible: backend.disks.length === 0
            width: parent.width
            text: backend.tr("インストールできるディスクが見つかりません。")
            color: Theme.warn
            font.family: Theme.sans
            font.pixelSize: 12
            topPadding: 4
        }

        Text {
            topPadding: 16
            bottomPadding: 8
            text: backend.tr("ファームウェア")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
        }

        Row {
            width: parent.width
            spacing: 10

            ZCard {
                width: (parent.width - 10) / 2
                height: 62
                title: "UEFI"
                subtitle: backend.tr("GPT + EFI システムパーティション")
                selected: root.app.uefi
                locked: !backend.grubUefi
                onClicked: root.app.uefi = true
            }
            ZCard {
                width: (parent.width - 10) / 2
                height: 62
                title: "BIOS / legacy"
                subtitle: "MBR"
                selected: !root.app.uefi
                locked: !backend.grubBios
                onClicked: root.app.uefi = false
            }
        }

        Text {
            topPadding: 18
            bottomPadding: 8
            text: backend.tr("パーティション")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
        }

        Row {
            width: parent.width
            height: 26
            spacing: 3

            Rectangle {
                visible: root.app.uefi
                width: root.app.uefi ? parent.width * 0.18 : 0
                height: 26
                color: "#2c2870"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: "EFI 512 MB"
                    color: "#ffffff"
                    font.family: Theme.brand
                    font.pixelSize: 10
                }
            }

            Rectangle {
                width: root.app.uefi ? parent.width * 0.82 - 3 : parent.width
                height: 26
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.p3 }
                    GradientStop { position: 1.0; color: Theme.p1 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: backend.tr("/ (ext4) 残り")
                    color: "#ffffff"
                    font.family: Theme.brand
                    font.pixelSize: 10
                }
            }
        }

        Text {
            width: parent.width
            topPadding: 12
            text: backend.tr("ディスク全体を消去して自動レイアウトします。ファイルシステムは ext4 固定です。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            topPadding: 12
            text: backend.tr("選択したディスクの内容はすべて消去されます。この操作は取り消せません。")
            color: Theme.warn
            font.family: Theme.sans
            font.pixelSize: 11
            leftPadding: 10
            wrapMode: Text.WordWrap

            Rectangle {
                width: 2
                height: parent.height
                color: Theme.warnLine
            }
        }
    }
}
