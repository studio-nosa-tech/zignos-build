import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app

    Column {
        width: parent.width
        spacing: 0

        Row {
            width: parent.width
            spacing: 12

            ZSelect {
                width: (parent.width - 12) / 2
                label: backend.tr("タイムゾーン")
                value: root.app.timezone
                model: backend.timezones.concat([{ value: "OTHER", label: backend.tr("その他（入力）") }])
                onSelected: function(v) {
                    root.app.timezone = v;
                    root.app.customTimezone = (v === "OTHER");
                }
            }

            ZSelect {
                width: (parent.width - 12) / 2
                label: backend.tr("ロケール")
                value: root.app.locale
                model: backend.locales
                onSelected: function(v) {
                    root.app.locale = v;
                }
            }
        }

        ZField {
            visible: root.app.customTimezone
            width: parent.width
            label: backend.tr("タイムゾーン名（/usr/share/zoneinfo）")
            placeholder: backend.tr("例: Asia/Tokyo")
            text: root.app.customTimezoneText
            onEdited: function(v) {
                root.app.customTimezoneText = v;
            }
        }

        Text {
            topPadding: 18
            bottomPadding: 8
            text: backend.tr("キーボード配列")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
        }

        ZSelect {
            width: parent.width
            label: backend.tr("コンソールキーマップ")
            value: root.app.keymap
            model: backend.keymaps.concat([{ value: "OTHER", label: backend.tr("その他（入力）") }])
            onSelected: function(v) {
                root.app.keymap = v;
                root.app.customKeymap = (v === "OTHER");
            }
        }

        ZField {
            visible: root.app.customKeymap
            width: parent.width
            label: backend.tr("キーマップ名（/usr/share/keymaps）")
            placeholder: backend.tr("例: us")
            text: root.app.customKeymapText
            onEdited: function(v) {
                root.app.customKeymapText = v;
            }
        }

        Text {
            topPadding: 18
            bottomPadding: 8
            text: backend.tr("入力テスト")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 12
            font.letterSpacing: 1.5
        }

        ZField {
            width: parent.width
            placeholder: backend.tr("ここでキー入力を確認")
        }

        Text {
            width: parent.width
            topPadding: 8
            text: backend.tr("タイムゾーンとキーマップは、存在しない名前だとインストール時に拒否されます。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }
    }
}
