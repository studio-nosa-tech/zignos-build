import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app
    property bool showLog: false

    function pad2(n) {
        return n < 10 ? "0" + n : "" + n;
    }

    function fmt(sec) {
        var s = Math.max(0, Math.floor(sec));
        return pad2(Math.floor(s / 60)) + ":" + pad2(s % 60);
    }

    function message() {
        if (backend.failed)
            return "ログを確認してください。";
        switch (backend.phase) {
        case "disk":
            return "パーティションを作成しています…";
        case "copy":
            return "Testing + KDE Plasma のファイルをコピーしています… ("
                    + backend.percent + "%)";
        case "configure":
            return "Live 専用の設定を削除し、ユーザーを作成しています…";
        case "boot":
            return "カーネルと initramfs をコピーしています…";
        case "grub":
            return "GRUB をインストールしています…";
        case "finish":
            return "初期設定を書き込んでいます…";
        case "done":
            return "Testing + KDE Plasma のインストールが完了しました";
        default:
            return "インストールを開始します";
        }
    }

    function stat() {
        var s = "経過 " + fmt(backend.elapsed);
        if (backend.totalBytes > 0)
            s += " · コピー " + (backend.copiedBytes / 1e9).toFixed(1)
                 + " / " + (backend.totalBytes / 1e9).toFixed(1) + " GB";
        else
            s += " · 準備中";
        return s;
    }

    Column {
        width: parent.width
        spacing: 0

        Row {
            width: parent.width
            height: 154
            spacing: 22

            ZRing {
                width: 150
                height: 150
                value: backend.percent
            }

            Column {
                width: parent.width - 172
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Text {
                    width: parent.width
                    text: backend.phaseMessage
                    color: Theme.tx
                    font.family: Theme.sans
                    font.pixelSize: 14
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
                Text {
                    width: parent.width
                    text: root.message()
                    color: Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
                Text {
                    width: parent.width
                    text: root.stat()
                    color: Theme.mut
                    font.family: Theme.mono
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
                Text {
                    visible: backend.failed
                    width: parent.width
                    text: backend.errorText
                    color: Theme.warn
                    font.family: Theme.sans
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }
            }
        }

        ZPhaseList {
            width: parent.width
            phase: backend.phase
            failed: backend.failed
        }

        Text {
            id: toggle
            topPadding: 8
            text: (root.showLog ? "\u25be " : "\u25b8 ") + "詳細ログ（コマンド出力）"
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 11

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.showLog = !root.showLog
            }
        }

        Rectangle {
            visible: root.showLog
            width: parent.width
            height: 112
            color: "#d905040c"
            border.width: 1
            border.color: Theme.ln
            clip: true

            Flickable {
                id: flick
                anchors.fill: parent
                clip: true
                contentWidth: Math.max(width, logText.implicitWidth)
                contentHeight: logText.implicitHeight + 12
                boundsBehavior: Flickable.StopAtBounds

                TextArea {
                    id: logText
                    x: 10
                    y: 6
                    width: Math.max(flick.width - 20, implicitWidth)
                    readOnly: true
                    text: backend.logText
                    color: Theme.mut
                    font.family: Theme.mono
                    font.pixelSize: 10
                    wrapMode: TextEdit.NoWrap
                    leftPadding: 0
                    topPadding: 0
                    onTextChanged: flick.contentY = Math.max(0, flick.contentHeight - flick.height)
                }
            }
        }
    }

    Connections {
        target: backend
        function onStatusChanged() {
            if (backend.failed)
                root.showLog = true;
        }
    }
}
