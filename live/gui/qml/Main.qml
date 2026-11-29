import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import QtQuick.Window
import "Theme.js" as Theme

ApplicationWindow {
    id: win
    visible: true
    title: "ZIGNOS Installer"
    color: Theme.deep
    width: backend.windowed ? backend.windowWidth : Screen.width
    height: backend.windowed ? backend.windowHeight : Screen.height
    flags: Qt.Window | Qt.FramelessWindowHint
    visibility: backend.windowed ? Window.Windowed : Window.FullScreen

    onClosing: function(close) {
        if (backend.running)
            close.accepted = false;
    }

    FontLoader {
        id: michroma
        source: "qrc:/fonts/Michroma-Regular.ttf"
    }

    QtObject {
        id: app

        readonly property var steps: [
            { key: "welcome", title: "ようこそ", eyebrow: "WELCOME",
              subtitle: "ZIGNOS へようこそ。インストールを始めましょう。" },
            { key: "locale", title: "地域・キー", eyebrow: "LOCALE",
              subtitle: "場所とキーボードを選びます。" },
            { key: "disk", title: "ディスク", eyebrow: "DISK",
              subtitle: "ZIGNOS を入れるディスクを選びます。" },
            { key: "user", title: "ユーザー", eyebrow: "USER",
              subtitle: "アカウントを作成します。" },
            { key: "summary", title: "確認", eyebrow: "SUMMARY",
              subtitle: "内容を確認してください。" },
            { key: "install", title: "インストール", eyebrow: "INSTALL",
              subtitle: "システムを構築しています…" },
            { key: "complete", title: "完了", eyebrow: "COMPLETE",
              subtitle: "おつかれさまでした。" }
        ]

        property int step: backend.initialStep
        property bool installStarted: false

        property string mode: "offline"
        property string timezone: "Asia/Tokyo"
        property bool customTimezone: false
        property string customTimezoneText: ""
        property string locale: backend.defaultLocale
        property string keymap: "jp106"
        property bool customKeymap: false
        property string customKeymapText: ""

        property bool uefi: backend.uefi
        property string disk: backend.disks.length > 0 ? backend.disks[0].dev : ""

        property string hostname: "zignos"
        property string username: "zignos"
        property string password: ""
        property string password2: ""
        property bool showPassword: false
        property bool hostnameTouched: false
        property bool usernameTouched: false
        property bool passwordTouched: false
        property bool userAttempted: false

        property bool wipeConfirmed: false
        property bool rebootAfter: true

        readonly property string effectiveTimezone: customTimezone ? customTimezoneText : timezone
        readonly property string effectiveKeymap: customKeymap ? customKeymapText : keymap

        function stepKey() {
            if (step < 0 || step >= steps.length)
                return "";
            return steps[step].key;
        }

        function hostnameOk() {
            return /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(hostname.trim());
        }

        function usernameOk() {
            var u = username.trim();
            return /^[a-z0-9_-]{1,32}$/.test(u) && u !== "root" && u !== "live";
        }

        function passwordOk() {
            return password.length >= 8 && password.indexOf(":") < 0
                    && password.indexOf("\n") < 0 && password === password2;
        }

        function userOk() {
            return hostnameOk() && usernameOk() && passwordOk();
        }

        function placeOk() {
            return locale.length > 0 && effectiveTimezone.length > 0
                    && effectiveKeymap.length > 0;
        }

        function canNext() {
            switch (stepKey()) {
            case "welcome":
                return true;
            case "locale":
                return placeOk();
            case "disk":
                return disk.length > 0;
            case "user":
                return userOk();
            case "summary":
                return wipeConfirmed;
            case "install":
                return backend.done || backend.failed;
            case "complete":
                return true;
            }
            return true;
        }

        function nextLabel() {
            switch (stepKey()) {
            case "summary":
                return "インストール開始";
            case "install":
                return backend.failed ? "終了"
                     : backend.done ? "完了へ" : "インストール中…";
            case "complete":
                return rebootAfter ? "再起動" : "終了";
            }
            return "次へ";
        }

        function go(n) {
            if (n < 0 || n >= steps.length)
                return;
            if (step === 5 && n < 5 && !backend.failed)
                return;
            step = n;
            if (n === 4)
                wipeConfirmed = false;
            if (n === 5 && !installStarted) {
                installStarted = true;
                Qt.callLater(function() { app.startInstall(); });
            }
        }

        function next() {
            switch (stepKey()) {
            case "user":
                userAttempted = true;
                if (!userOk())
                    return;
                go(step + 1);
                return;
            case "summary":
                if (!wipeConfirmed)
                    return;
                go(step + 1);
                return;
            case "install":
                if (backend.done)
                    go(step + 1);
                else if (backend.failed)
                    backend.quitApplication();
                return;
            case "complete":
                if (rebootAfter)
                    backend.reboot();
                else
                    backend.quitApplication();
                return;
            }
            go(step + 1);
        }

        function startInstall() {
            if (!userOk() || !placeOk() || disk.length === 0) {
                backend.startInstall({});
                return;
            }
            backend.startInstall({
                disk: disk,
                firmware: uefi ? "uefi" : "bios",
                hostname: hostname.trim(),
                user: username.trim(),
                password: password,
                locale: locale,
                keymap: effectiveKeymap,
                timezone: effectiveTimezone
            });
        }
    }

    ZStarfield {
        anchors.fill: parent
    }

    Item {
        id: panel
        width: 1000
        height: 660
        anchors.centerIn: parent
        scale: Math.min(1, win.width / 1000, win.height / 660)

        Shape {
            anchors.fill: parent
            ShapePath {
                fillColor: Theme.bg
                strokeWidth: 1
                strokeColor: Theme.ln
                PathSvg {
                    path: "M0 0 L" + panel.width + " 0 L" + panel.width + " "
                          + (panel.height - 26) + " L" + (panel.width - 26) + " "
                          + panel.height + " L0 " + panel.height + " Z"
                }
            }
        }

        ZSidebar {
            width: 230
            height: parent.height
            steps: app.steps
            current: app.step
            releaseName: backend.releaseName
            versionId: backend.versionId
        }

        Item {
            id: main
            x: 230
            width: 770
            height: 660

            Image {
                id: planet
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 230
                source: "qrc:/assets/planet.jpg"
                fillMode: Image.PreserveAspectCrop
                opacity: 0.5
                smooth: true
            }

            Rectangle {
                anchors.fill: planet
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.bg }
                    GradientStop { position: 0.55; color: "#0007060f" }
                }
            }

            Item {
                x: 34
                y: 24
                width: 702
                height: 90

                Text {
                    text: "STEP 0" + (app.step + 1) + " / 0" + app.steps.length
                          + " — " + app.steps[app.step].eyebrow
                    color: Theme.p2
                    font.family: Theme.brand
                    font.pixelSize: 10
                    font.letterSpacing: 3
                }

                Text {
                    y: 18
                    width: parent.width
                    text: app.steps[app.step].title
                    color: Theme.tx
                    font.family: Theme.sans
                    font.pixelSize: 22
                    font.bold: true
                    font.letterSpacing: 0.5
                    elide: Text.ElideRight
                }

                Text {
                    y: 52
                    width: parent.width
                    text: app.steps[app.step].subtitle
                    color: Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }

                Rectangle {
                    y: 84
                    width: parent.width
                    height: 2
                    color: Theme.ln

                    Rectangle {
                        width: parent.width * (app.step + 1) / app.steps.length
                        height: 2
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.p3 }
                            GradientStop { position: 1.0; color: Theme.p2 }
                        }
                        Behavior on width { NumberAnimation { duration: 300 } }
                    }
                }
            }

            Item {
                id: body
                x: 34
                y: 128
                width: 702
                height: 460
                clip: true

                WelcomeScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 0
                    opacity: app.step === 0 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                LocaleScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 1
                    opacity: app.step === 1 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                DiskScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 2
                    opacity: app.step === 2 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                UserScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 3
                    opacity: app.step === 3 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                SummaryScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 4
                    opacity: app.step === 4 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                InstallScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 5
                    opacity: app.step === 5 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                FinishScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.step === 6
                    opacity: app.step === 6 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
            }

            Item {
                id: nav
                x: 0
                y: 588
                width: 770
                height: 72

                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillColor: Theme.navBg
                        strokeWidth: 1
                        strokeColor: Theme.ln
                        PathSvg {
                            path: "M0 0 L" + nav.width + " 0 L" + nav.width + " "
                                  + (nav.height - 26) + " L" + (nav.width - 26) + " "
                                  + nav.height + " L0 " + nav.height + " Z"
                        }
                    }
                }

                Row {
                    x: 34
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    ZButton {
                        text: "キャンセル"
                        visible: app.step < 5
                        onClicked: modal.opened = true
                    }
                    ZButton {
                        text: "戻る"
                        visible: app.step > 0 && app.step < 5
                        onClicked: app.go(app.step - 1)
                    }
                }

                ZButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 34
                    anchors.verticalCenter: parent.verticalCenter
                    text: app.nextLabel()
                    primary: true
                    enabled: app.step === 5 ? (backend.done || backend.failed)
                           : app.canNext()
                    onClicked: app.next()
                }
            }
        }

        ZModal {
            id: modal
            anchors.fill: parent
            onExitRequested: backend.quitApplication()
        }
    }

    Component.onCompleted: {
        if (app.step === 5 && !app.installStarted) {
            if (backend.demo) {
                // A screenshot/demo run may start directly on the install
                // page; it never passed through the user page.
                app.password = "zignos-demo";
                app.password2 = "zignos-demo";
            }
            app.installStarted = true;
            Qt.callLater(function() { app.startInstall(); });
        }
    }
}
