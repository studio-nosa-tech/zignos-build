import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app

    function strengthPercent(v) {
        if (!v) return 0;
        var s = 0;
        if (v.length >= 8) s++;
        if (v.length >= 12) s++;
        if (/[a-z]/.test(v) && /[A-Z]/.test(v)) s++;
        if (/[0-9]/.test(v)) s++;
        if (/[^A-Za-z0-9]/.test(v)) s++;
        return s >= 5 ? 100 : s >= 3 ? 75 : s >= 2 ? 45 : 15;
    }

    function strengthLabel(v) {
        var p = strengthPercent(v);
        if (p === 0) return "—";
        if (p >= 100) return backend.tr("強");
        if (p >= 75) return backend.tr("中");
        return backend.tr("弱");
    }

    function strengthColor(v) {
        var p = strengthPercent(v);
        if (p >= 100) return "#8ee6b0";
        if (p >= 75) return Theme.p2;
        return Theme.warnLine;
    }

    Column {
        width: parent.width
        spacing: 0

        ZField {
            width: parent.width
            label: backend.tr("ホスト名")
            text: root.app.hostname
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            error: (root.app.hostnameTouched || root.app.userAttempted) && !root.app.hostnameOk()
                   ? backend.tr("英数字と -（先頭と末尾は英数字、63文字以内）") : ""
            onEdited: function(v) {
                root.app.hostname = v;
                root.app.hostnameTouched = true;
            }
        }

        ZField {
            width: parent.width
            label: backend.tr("ユーザー名")
            text: root.app.username
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            error: (root.app.usernameTouched || root.app.userAttempted) && !root.app.usernameOk()
                   ? backend.tr("小文字英数字と _ -（1〜32文字、root / live は不可）") : ""
            onEdited: function(v) {
                root.app.username = v;
                root.app.usernameTouched = true;
            }
        }

        Row {
            width: parent.width
            spacing: 12

            ZField {
                width: (parent.width - 12) / 2
                label: backend.tr("パスワード")
                placeholder: backend.tr("8文字以上")
                password: true
                showPassword: root.app.showPassword
                text: root.app.password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                onEdited: function(v) {
                    root.app.password = v;
                    root.app.passwordTouched = true;
                }
            }

            ZField {
                width: (parent.width - 12) / 2
                label: backend.tr("確認用")
                placeholder: backend.tr("もう一度入力")
                password: true
                showPassword: root.app.showPassword
                text: root.app.password2
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                onEdited: function(v) {
                    root.app.password2 = v;
                    root.app.passwordTouched = true;
                }
            }
        }

        Row {
            width: parent.width
            spacing: 10

            Rectangle {
                width: 210
                height: 4
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.ln

                Rectangle {
                    width: parent.width * root.strengthPercent(root.app.password) / 100
                    height: 4
                    color: root.strengthColor(root.app.password)
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: backend.tr("強度: ") + root.strengthLabel(root.app.password)
                color: Theme.mut
                font.family: Theme.sans
                font.pixelSize: 10
            }
        }

        Text {
            width: parent.width
            topPadding: 4
            visible: root.app.passwordTouched && !root.app.passwordOk()
            text: {
                if (root.app.password.length < 8)
                    return backend.tr("パスワードは8文字以上にしてください。");
                if (root.app.password.indexOf(":") >= 0)
                    return backend.tr("パスワードに : は使えません。");
                if (root.app.password !== root.app.password2)
                    return backend.tr("確認用パスワードが一致しません。");
                return "";
            }
            color: Theme.warn
            font.family: Theme.sans
            font.pixelSize: 10
        }

        Text {
            topPadding: 2
            text: root.app.showPassword ? backend.tr("パスワードを隠す") : backend.tr("パスワードを表示")
            color: Theme.p2
            font.family: Theme.sans
            font.pixelSize: 11
            font.underline: true

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.app.showPassword = !root.app.showPassword
            }
        }

        Text {
            width: parent.width
            topPadding: 14
            text: backend.tr("このユーザーには管理者権限 (wheel) が付与されます。")
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 10
        }
    }
}
