import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app

    Column {
        width: parent.width
        spacing: 0

        Item {
            width: parent.width
            height: 130

            ZOrbit {
                anchors.centerIn: parent
                width: 250
                height: 130
                ringOpacity: 0.9
            }
            ZLogo {
                anchors.centerIn: parent
                markSize: 130
                wordmark: true
            }
        }

        Text {
            width: parent.width
            topPadding: 2
            text: "Beyond the Limits."
            color: Theme.p2
            font.family: Theme.brand
            font.pixelSize: 15
            font.letterSpacing: 3
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            width: parent.width
            topPadding: 6
            text: backend.tr("ゼロからビルドする、ソースベースの Linux。\n必要なものは、自分で選んで入れる。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            lineHeight: 1.5
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            topPadding: 12
            bottomPadding: 6
            text: backend.tr("インストール方法")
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
                height: 58
                title: backend.tr("オフライン")
                subtitle: backend.tr("すぐに終わる · Testing + KDE Plasma をコピー")
                selected: root.app.mode === "offline"
                onClicked: root.app.mode = "offline"
            }
            ZCard {
                width: (parent.width - 10) / 2
                height: 58
                title: backend.tr("オンライン")
                subtitle: backend.tr("stage3 から stable をビルド")
                tag: backend.onlineAvailable ? "stable" : backend.tr("利用不可")
                locked: !backend.onlineAvailable
                selected: root.app.mode === "online"
                onClicked: root.app.mode = "online"
            }
        }

        Text {
            width: parent.width
            topPadding: 4
            text: root.app.mode === "online"
                  ? backend.tr("stable stage3 を取得し、選択したソフトウェアをソースからビルドします。Plasma は 8〜15 時間かかる場合があります。")
                  : backend.tr("Live メディアの Testing + KDE Plasma 環境をそのままディスクへコピーします。")
                    + backend.tr("ビルドなしで短時間で終わります。追加ソフトは再起動後に zpkg で入れられます。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            lineHeight: 1.5
            wrapMode: Text.WordWrap
        }

        Text {
            topPadding: 12
            bottomPadding: 6
            text: backend.tr("このシステム")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
        }

        Flow {
            width: parent.width
            spacing: 8

            ZChip {
                text: (backend.uefi ? "\u2713 UEFI" : "\u2713 BIOS")
                interactive: false
            }
            ZChip {
                text: backend.ramText.length > 0 ? "\u2713 RAM " + backend.ramText : "\u2713 RAM"
                interactive: false
            }
            ZChip {
                text: backend.disks.length > 0 ? "\u2713 " + backend.disks.length + backend.tr(" 台のディスク")
                                               : backend.tr("\u2713 ディスク")
                interactive: false
            }
            ZChip {
                text: backend.networkReady ? backend.tr("✓ ネットワーク")
                      : backend.networkChecking ? backend.tr("… 確認中")
                      : backend.tr("✓ オフライン")
                interactive: false
            }
        }

        Row {
            width: parent.width
            topPadding: 6
            spacing: 8

            ZButton {
                id: wifiButton
                text: backend.networkReady ? backend.tr("ネットワーク確認済み")
                                           : backend.tr("WiFi / ネットワーク")
                primary: root.app.mode === "online" && !backend.networkReady
                enabled: backend.wifiAvailable || !backend.networkReady
                onClicked: wifiDialog.opened = true
            }
            Text {
                width: parent.width - wifiButton.width - parent.spacing - 8
                anchors.verticalCenter: parent.verticalCenter
                text: backend.networkChecking ? backend.tr("接続を確認しています…")
                      : backend.networkError.length > 0 ? backend.networkError
                      : backend.networkReady ? "" : backend.tr("オンラインにはネットワークが必要です")
                color: Theme.mut
                font.family: Theme.sans
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }
        }

        Text {
            width: parent.width
            topPadding: 4
            text: root.app.mode === "online"
                  ? backend.tr("要件: stable stage3 / ネットワーク / 20 GB 以上（Plasma は 40 GB 以上）")
                  : backend.tr("要件: UEFI / RAM 8 GB / 空き 120 GB / ネットワーク。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
        }
    }

    ZWifiDialog {
        id: wifiDialog
        app: root.app
        anchors.fill: parent
    }
}
