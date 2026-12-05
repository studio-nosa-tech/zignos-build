import QtQuick
import "Theme.js" as Theme

Column {
    id: root
    property string phase: "idle"
    property string mode: "offline"
    property bool failed: false
    property var offlineLabels: [
        backend.tr("ディスクの準備"),
        backend.tr("システムのコピー"),
        backend.tr("ユーザー / Live 設定"),
        backend.tr("ブートローダ"),
        backend.tr("仕上げ")
    ]
    property var onlineLabels: [
        backend.tr("stage3 ダウンロード"),
        backend.tr("ディスクの準備"),
        backend.tr("stage3 の展開"),
        backend.tr("パッケージ"),
        backend.tr("ユーザー / サービス"),
        backend.tr("ブートローダ"),
        backend.tr("仕上げ")
    ]
    property var labels: mode === "online" ? onlineLabels : offlineLabels
    spacing: 0

    function rank(p) {
        if (mode === "online") {
            if (p === "download") return 0;
            if (p === "disk") return 1;
            if (p === "extract") return 2;
            if (p === "packages") return 3;
            if (p === "configure") return 4;
            if (p === "boot" || p === "grub") return 5;
            if (p === "finish") return 6;
            if (p === "done") return 7;
            return -1;
        }
        if (p === "disk") return 0;
        if (p === "copy") return 1;
        if (p === "configure") return 2;
        if (p === "boot" || p === "grub") return 3;
        if (p === "finish") return 4;
        if (p === "done") return 5;
        return -1;
    }

    Repeater {
        model: root.labels
        delegate: Item {
            width: root.width
            height: 26

            Rectangle {
                visible: index !== root.labels.length - 1
                x: 5
                y: 16
                width: 1
                height: parent.height - 4
                color: Theme.ln
            }

            Rectangle {
                x: 5
                y: 9
                width: 8
                height: 8
                rotation: 45
                color: index < root.rank(root.phase) ? Theme.p3
                     : index === root.rank(root.phase) ? Theme.p2 : "transparent"
                border.width: index > root.rank(root.phase) ? 1 : 0
                border.color: Theme.mut
            }

            Text {
                x: 28
                anchors.verticalCenter: parent.verticalCenter
                text: modelData
                color: index === root.rank(root.phase) ? "#ffffff"
                     : index < root.rank(root.phase) ? Theme.tx : Theme.mut
                font.family: Theme.sans
                font.pixelSize: 12
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: index < root.rank(root.phase) ? backend.tr("完了")
                    : index === root.rank(root.phase) ? (root.failed ? backend.tr("失敗") : backend.tr("実行中"))
                    : backend.tr("待機")
                color: index === root.rank(root.phase) && root.failed ? Theme.warn
                     : index === root.rank(root.phase) ? "#ffffff" : Theme.mut
                font.family: Theme.sans
                font.pixelSize: 10
            }
        }
    }
}
