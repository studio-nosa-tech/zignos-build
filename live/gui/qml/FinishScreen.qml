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
            height: 150

            ZOrbit {
                anchors.centerIn: parent
                width: 250
                height: 150
                ringOpacity: 0.8
            }
            ZLogo {
                anchors.centerIn: parent
                markSize: 150
                wordmark: true
            }
        }

        Text {
            width: parent.width
            topPadding: 2
            text: "INSTALLATION COMPLETE"
            color: Theme.p2
            font.family: Theme.brand
            font.pixelSize: 15
            font.letterSpacing: 3
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            width: parent.width
            topPadding: 8
            text: backend.tr("ZIGNOS のインストールが完了しました。\nメディアを取り出して再起動してください。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            lineHeight: 1.5
            horizontalAlignment: Text.AlignHCenter
        }

        Item {
            width: parent.width
            height: 58

            ZCheck {
                width: 430
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                checked: root.app.rebootAfter
                text: backend.tr("今すぐ再起動する")
                onToggled: root.app.rebootAfter = !root.app.rebootAfter
            }
        }

        Text {
            width: parent.width
            text: root.app.mode === "online"
                  ? "stable " + backend.stage3Release + backend.tr(" と選択したソフトウェアが導入されました。")
                    + backend.tr("追加ソフトは zpkg でいつでも入れられます。")
                  : backend.tr("Testing + KDE Plasma が導入されました。追加ソフトは zpkg でいつでも入れられます。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            topPadding: 6
            text: backend.tr("チェックを外すと「終了」ボタンになります。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
