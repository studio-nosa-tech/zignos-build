import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app

    Column {
        width: parent.width
        spacing: 0

        SummaryRow {
            label: backend.tr("インストール方法")
            value: root.app.mode === "online"
                   ? backend.tr("オンライン（stable stage3 + ソースビルド）")
                   : backend.tr("オフライン（Live 環境をコピー）")
        }
        SummaryRow {
            label: backend.tr("インストール先")
            value: root.app.disk + backend.tr(" · ディスク全体を消去")
        }
        SummaryRow {
            label: backend.tr("ファームウェア")
            value: root.app.uefi ? "UEFI (GPT + ESP)" : "BIOS / legacy (MBR)"
        }
        SummaryRow {
            label: backend.tr("インストール内容")
            value: root.app.contentText()
        }
        SummaryRow {
            visible: root.app.mode === "online"
            label: "stage3"
            value: backend.stage3Release + " · "
                   + Math.round(backend.stage3Size / 1048576) + " MiB"
        }
        SummaryRow {
            visible: root.app.mode === "online"
                   && (root.app.plasma || root.app.tessa)
            label: "GPU"
            value: root.app.videoCards
        }
        SummaryRow {
            label: backend.tr("ホスト名")
            value: root.app.hostname
        }
        SummaryRow {
            label: backend.tr("ユーザー")
            value: root.app.username
        }
        SummaryRow {
            label: backend.tr("地域")
            value: root.app.effectiveTimezone + " / " + root.app.locale
                   + " / " + root.app.effectiveKeymap
        }

        Rectangle {
            width: parent.width
            height: 86
            color: "#66161130"
            border.width: 1
            border.color: Theme.ln

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                ZCheck {
                    width: parent.width
                    checked: root.app.wipeConfirmed
                    text: root.app.disk + backend.tr(" の内容がすべて消去されることを理解しました。この操作は取り消せません。")
                    onToggled: root.app.wipeConfirmed = !root.app.wipeConfirmed
                }

                Text {
                    width: parent.width
                    text: root.app.wipeConfirmed ? "" : backend.tr("チェックするとインストールを開始できます。")
                    color: Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 10
                }
            }
        }
    }
}
