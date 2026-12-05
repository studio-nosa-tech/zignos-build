import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property QtObject app
    property bool opened: false
    property string selectedSsid: ""

    visible: opened
    enabled: opened
    z: 100

    onOpenedChanged: {
        if (opened) {
            backend.scanWifi();
            backend.refreshNetwork();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#cc05040a"

        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }
    }

    Rectangle {
        width: 620
        height: 400
        anchors.centerIn: parent
        color: Theme.bg
        border.width: 1
        border.color: Theme.p2

        Column {
            x: 24
            y: 18
            width: parent.width - 48
            spacing: 9

            Row {
                width: parent.width
                Text {
                    width: parent.width - 90
                    text: backend.tr("WiFi に接続")
                    color: Theme.tx
                    font.family: Theme.sans
                    font.pixelSize: 18
                    font.bold: true
                }
                Text {
                    width: 90
                    horizontalAlignment: Text.AlignRight
                    text: backend.networkReady ? backend.tr("接続済み")
                         : backend.networkChecking ? backend.tr("確認中…") : backend.tr("未接続")
                    color: backend.networkReady ? Theme.p2 : Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 11
                }
            }

            Text {
                width: parent.width
                text: backend.wifiAvailable
                      ? backend.tr("SSID を選び、パスワードを入力してください。オープンなネットワークは空欄で構いません。")
                      : backend.tr("WiFi デバイスまたはファームウェアが見つかりません。有線 LAN を使用してください。")
                color: Theme.mut
                font.family: Theme.sans
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }

            Rectangle {
                width: parent.width
                height: 132
                color: "#66161130"
                border.width: 1
                border.color: Theme.ln

                ListView {
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true
                    model: backend.wifiNetworks

                    delegate: Rectangle {
                        width: parent.width
                        height: 32
                        color: root.selectedSsid === modelData.ssid ? "#337c6cff"
                               : "transparent"

                        Text {
                            x: 10
                            width: parent.width - 150
                            anchors.verticalCenter: parent.verticalCenter
                            text: (modelData.active ? "\u2713 " : "") + modelData.ssid
                            color: Theme.tx
                            font.family: Theme.sans
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        Text {
                            x: parent.width - 140
                            width: 130
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: modelData.signal + "% · " + modelData.security
                            color: Theme.mut
                            font.family: Theme.sans
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedSsid = modelData.ssid;
                                ssidField.text = modelData.ssid;
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: backend.wifiScanning || backend.wifiNetworks.length === 0
                    text: backend.wifiScanning ? backend.tr("スキャン中…") : backend.tr("ネットワークが見つかりません")
                    color: Theme.mut
                    font.family: Theme.sans
                    font.pixelSize: 11
                }
            }

            Row {
                width: parent.width
                spacing: 8

                ZField {
                    id: ssidField
                    width: (parent.width - 8) / 2
                    label: "SSID"
                    placeholder: backend.tr("ネットワーク名")
                    onEdited: function(v) { root.selectedSsid = v; }
                }
                ZField {
                    id: passwordField
                    width: (parent.width - 8) / 2
                    label: backend.tr("パスワード")
                    placeholder: backend.tr("空欄 = オープン")
                    password: true
                }
            }

            Text {
                width: parent.width
                text: backend.wifiError
                visible: backend.wifiError.length > 0
                color: Theme.warn
                font.family: Theme.sans
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }

            Row {
                width: parent.width
                spacing: 8

                ZButton {
                    text: backend.wifiScanning ? backend.tr("スキャン中…") : backend.tr("再スキャン")
                    enabled: !backend.wifiScanning && !backend.wifiConnecting
                    onClicked: backend.scanWifi()
                }
                ZButton {
                    text: backend.wifiConnecting ? backend.tr("接続中…") : backend.tr("接続")
                    primary: true
                    enabled: backend.wifiAvailable && !backend.wifiConnecting
                             && (root.selectedSsid.length > 0 || ssidField.text.length > 0)
                    onClicked: backend.connectWifi(
                                   root.selectedSsid.length > 0 ? root.selectedSsid : ssidField.text,
                                   passwordField.text)
                }
                ZButton {
                    text: backend.tr("閉じる")
                    onClicked: root.opened = false
                }
            }
        }
    }
}
