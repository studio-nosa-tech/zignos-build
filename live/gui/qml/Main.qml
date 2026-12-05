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

        readonly property var offlineSteps: [
            { key: "welcome", title: backend.tr("ようこそ"), eyebrow: "WELCOME",
              subtitle: backend.tr("ZIGNOS へようこそ。インストールを始めましょう。") },
            { key: "locale", title: backend.tr("地域・キー"), eyebrow: "LOCALE",
              subtitle: backend.tr("場所とキーボードを選びます。") },
            { key: "disk", title: backend.tr("ディスク"), eyebrow: "DISK",
              subtitle: backend.tr("ZIGNOS を入れるディスクを選びます。") },
            { key: "user", title: backend.tr("ユーザー"), eyebrow: "USER",
              subtitle: backend.tr("アカウントを作成します。") },
            { key: "summary", title: backend.tr("確認"), eyebrow: "SUMMARY",
              subtitle: backend.tr("内容を確認してください。") },
            { key: "install", title: backend.tr("インストール"), eyebrow: "INSTALL",
              subtitle: backend.tr("システムを構築しています…") },
            { key: "complete", title: backend.tr("完了"), eyebrow: "COMPLETE",
              subtitle: backend.tr("おつかれさまでした。") }
        ]
        readonly property var onlineSteps: [
            { key: "welcome", title: backend.tr("ようこそ"), eyebrow: "WELCOME",
              subtitle: backend.tr("ZIGNOS へようこそ。インストールを始めましょう。") },
            { key: "locale", title: backend.tr("地域・キー"), eyebrow: "LOCALE",
              subtitle: backend.tr("場所とキーボードを選びます。") },
            { key: "disk", title: backend.tr("ディスク"), eyebrow: "DISK",
              subtitle: backend.tr("ZIGNOS を入れるディスクを選びます。") },
            { key: "user", title: backend.tr("ユーザー"), eyebrow: "USER",
              subtitle: backend.tr("アカウントを作成します。") },
            { key: "software", title: backend.tr("ソフトウェア"), eyebrow: "SOFTWARE",
              subtitle: backend.tr("追加するソフトウェアと GPU を選びます。") },
            { key: "summary", title: backend.tr("確認"), eyebrow: "SUMMARY",
              subtitle: backend.tr("内容を確認してください。") },
            { key: "install", title: backend.tr("インストール"), eyebrow: "INSTALL",
              subtitle: backend.tr("システムを構築しています…") },
            { key: "complete", title: backend.tr("完了"), eyebrow: "COMPLETE",
              subtitle: backend.tr("おつかれさまでした。") }
        ]

        property string mode: backend.initialMode
        readonly property var steps: mode === "online" ? onlineSteps : offlineSteps
        property int step: Math.min(Math.max(0, backend.initialStep), steps.length - 1)
        property bool installStarted: false

        property string timezone: backend.uiLanguage === "en" ? "UTC" : "Asia/Tokyo"
        property bool customTimezone: false
        property string customTimezoneText: ""
        property string locale: backend.defaultLocale
        property string keymap: backend.uiLanguage === "en" ? "us" : "jp106"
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

        property bool plasma: true
        property bool kdeApps: false
        property bool tessa: false
        property bool flatpak: false
        property bool ssh: false
        property bool network: true
        property bool japanese: backend.uiLanguage !== "en"
        property string videoCards: backend.detectedVideoCards

        property bool wipeConfirmed: false
        property bool rebootAfter: true

        readonly property string effectiveTimezone: customTimezone ? customTimezoneText : timezone
        readonly property string effectiveKeymap: customKeymap ? customKeymapText : keymap

        function stepKey() {
            if (step < 0 || step >= steps.length)
                return "";
            return steps[step].key;
        }

        function indexOfKey(key) {
            for (var i = 0; i < steps.length; ++i) {
                if (steps[i].key === key)
                    return i;
            }
            return -1;
        }

        function goToKey(key) {
            var i = indexOfKey(key);
            if (i >= 0)
                go(i);
        }

        function summaryIndex() { return indexOfKey("summary"); }
        function installIndex() { return indexOfKey("install"); }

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

        function softwareOk() {
            if (!plasma && kdeApps)
                return false;
            if (flatpak && !plasma && !tessa)
                return false;
            if (japanese && !plasma)
                return false;
            if ((plasma || tessa) && videoCards.length === 0)
                return false;
            return true;
        }

        function canNext() {
            switch (stepKey()) {
            case "welcome":
                return mode === "offline"
                        || (backend.onlineAvailable && backend.networkReady);
            case "locale":
                return placeOk();
            case "disk":
                return disk.length > 0;
            case "user":
                return userOk();
            case "software":
                return softwareOk();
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
                return backend.tr("インストール開始");
            case "install":
                return backend.failed ? backend.tr("終了")
                     : backend.done ? backend.tr("完了へ") : backend.tr("インストール中…");
            case "complete":
                return rebootAfter ? backend.tr("再起動") : backend.tr("終了");
            }
            return backend.tr("次へ");
        }

        function go(n) {
            if (n < 0 || n >= steps.length)
                return;
            if (stepKey() === "install" && steps[n].key !== "complete" && !backend.failed)
                return;
            if (steps[n].key === "summary")
                wipeConfirmed = false;
            if (steps[n].key === "install" && !installStarted) {
                installStarted = true;
                Qt.callLater(function() { app.startInstall(); });
            }
            step = n;
        }

        function next() {
            switch (stepKey()) {
            case "user":
                userAttempted = true;
                if (!userOk())
                    return;
                go(step + 1);
                return;
            case "software":
                if (!softwareOk())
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
                    goToKey("complete");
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

        function contentText() {
            if (mode === "offline")
                return backend.tr("testing + KDE Plasma 6（Live 環境をコピー）");
            var parts = ["stable " + backend.stage3Release]
            if (plasma)
                parts.push("KDE Plasma 6")
            if (kdeApps)
                parts.push(backend.tr("KDE アプリ"))
            if (tessa)
                parts.push("Tessa")
            if (flatpak)
                parts.push("Flatpak")
            if (japanese)
                parts.push(backend.tr("日本語入力"))
            if (ssh)
                parts.push("SSH")
            if (network)
                parts.push("NetworkManager + WiFi")
            if (parts.length === 1)
                parts.push(backend.tr("最小 CLI"))
            return parts.join(" / ")
        }

        function startInstall() {
            if (!userOk() || !placeOk() || disk.length === 0) {
                backend.startInstall({});
                return;
            }
            backend.startInstall({
                mode: mode,
                disk: disk,
                firmware: uefi ? "uefi" : "bios",
                hostname: hostname.trim(),
                user: username.trim(),
                password: password,
                locale: locale,
                keymap: effectiveKeymap,
                timezone: effectiveTimezone,
                plasma: plasma,
                kde_apps: kdeApps,
                tessa: tessa,
                flatpak: flatpak,
                ssh: ssh,
                network: network,
                japanese: japanese,
                video_cards: videoCards
            });
        }

        onModeChanged: {
            if (typeof steps === "undefined")
                return;
            if (step >= steps.length)
                step = steps.length - 1;
            if (mode === "offline" && stepKey() === "software")
                step = summaryIndex();
        }

        onStepChanged: {
            if (typeof steps === "undefined")
                return;
            if (stepKey() === "software" && videoCards.length === 0)
                videoCards = backend.detectedVideoCards;
        }

        onPlasmaChanged: {
            if (!plasma) {
                kdeApps = false;
                japanese = false;
            }
            if (!plasma && !tessa)
                flatpak = false;
        }

        onTessaChanged: {
            if (!plasma && !tessa)
                flatpak = false;
        }

        Component.onCompleted: {
            step = Math.min(Math.max(0, backend.initialStep), steps.length - 1);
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
                    enabled: app.stepKey() === "welcome"
                    opacity: app.stepKey() === "welcome" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                LocaleScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "locale"
                    opacity: app.stepKey() === "locale" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                DiskScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "disk"
                    opacity: app.stepKey() === "disk" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                UserScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "user"
                    opacity: app.stepKey() === "user" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                SoftwareScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "software"
                    opacity: app.stepKey() === "software" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                SummaryScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "summary"
                    opacity: app.stepKey() === "summary" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                InstallScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "install"
                    opacity: app.stepKey() === "install" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                FinishScreen {
                    app: app
                    anchors.fill: parent
                    enabled: app.stepKey() === "complete"
                    opacity: app.stepKey() === "complete" ? 1 : 0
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
                        text: backend.tr("キャンセル")
                        visible: app.stepKey() !== "install"
                                 && app.stepKey() !== "complete"
                        onClicked: modal.opened = true
                    }
                    ZButton {
                        text: backend.tr("戻る")
                        visible: app.step > 0
                                 && app.stepKey() !== "install"
                                 && app.stepKey() !== "complete"
                        onClicked: app.go(app.step - 1)
                    }
                }

                ZButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 34
                    anchors.verticalCenter: parent.verticalCenter
                    text: app.nextLabel()
                    primary: true
                    enabled: app.stepKey() === "install"
                             ? (backend.done || backend.failed)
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
        if (app.stepKey() === "install" && !app.installStarted) {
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
