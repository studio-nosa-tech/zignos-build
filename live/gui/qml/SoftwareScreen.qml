import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app

    Column {
        width: parent.width
        spacing: 8

        Text {
            text: backend.tr("デスクトップ")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
            bottomPadding: 2
        }

        ZCheck {
            width: parent.width
            checked: root.app.plasma
            text: "KDE Plasma 6（stable / SDDM）"
            onToggled: root.app.plasma = !root.app.plasma
        }
        ZCheck {
            width: parent.width
            checked: root.app.kdeApps
            opacity: root.app.plasma ? 1 : 0.45
            text: backend.tr("KDE アプリ（Dolphin / Kate / Spectacle など 11 個）")
            onToggled: {
                if (root.app.plasma)
                    root.app.kdeApps = !root.app.kdeApps;
            }
        }
        ZCheck {
            width: parent.width
            checked: root.app.tessa
            text: backend.tr("Tessa（タイル型 Wayland コンポジタ）")
            onToggled: root.app.tessa = !root.app.tessa
        }
        ZCheck {
            width: parent.width
            checked: root.app.japanese
            opacity: root.app.plasma ? 1 : 0.45
            text: backend.tr("日本語入力（fcitx5 + Mozc / Plasma）")
            onToggled: {
                if (root.app.plasma)
                    root.app.japanese = !root.app.japanese;
            }
        }

        Text {
            topPadding: 4
            text: backend.tr("追加ソフト")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
            bottomPadding: 2
        }

        ZCheck {
            width: parent.width
            checked: root.app.flatpak
            opacity: (root.app.plasma || root.app.tessa) ? 1 : 0.45
            text: "Flatpak + xdg-desktop-portal"
            onToggled: {
                if (root.app.plasma || root.app.tessa)
                    root.app.flatpak = !root.app.flatpak;
            }
        }
        ZCheck {
            width: parent.width
            checked: root.app.ssh
            text: backend.tr("OpenSSH サーバー（sshd）")
            onToggled: root.app.ssh = !root.app.ssh
        }
        ZCheck {
            width: parent.width
            checked: root.app.network
            text: backend.tr("NetworkManager + WiFi ファームウェア")
            onToggled: root.app.network = !root.app.network
        }

        ZSelect {
            width: parent.width
            visible: root.app.plasma || root.app.tessa
            label: "GPU / VIDEO_CARDS"
            model: backend.videoCardOptions
            value: root.app.videoCards
            placeholder: backend.tr("検出中…")
            onSelected: function(v) { root.app.videoCards = v; }
        }

        Rectangle {
            width: parent.width
            height: warning.contentHeight + 20
            color: "#66161130"
            border.width: 1
            border.color: Theme.ln

            Text {
                id: warning
                anchors.fill: parent
                anchors.margins: 9
                text: backend.tr("stable stage3 をダウンロードし、選択したソフトウェアをソースからビルドします。")
                      + backend.tr(" Plasma まで入れると 8〜15 時間・20〜30 GB かかる場合があります。")
                      + backend.tr(" 最小構成でもカーネルのビルドに 30〜60 分かかります。")
                color: Theme.mut
                font.family: Theme.sans
                font.pixelSize: 10
                lineHeight: 1.4
                wrapMode: Text.WordWrap
            }
        }
    }
}
