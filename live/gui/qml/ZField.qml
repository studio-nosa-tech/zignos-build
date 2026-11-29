import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property string label: ""
    property string placeholder: ""
    property alias text: input.text
    property bool password: false
    property bool showPassword: false
    property string error: ""
    property int inputMethodHints: Qt.ImhNone
    signal edited(string value)

    implicitHeight: 58 + (error.length > 0 ? 16 : 0)

    Text {
        x: 0
        y: 0
        text: root.label
        color: Theme.mut
        font.family: Theme.sans
        font.pixelSize: 12
    }

    Rectangle {
        id: box
        x: 0
        y: 18
        width: parent.width
        height: 36
        color: Theme.fieldBg
        border.width: 1
        border.color: input.activeFocus ? Theme.p2 : Theme.ln
    }

    TextInput {
        id: input
        anchors.fill: box
        anchors.leftMargin: 11
        anchors.rightMargin: 11
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.tx
        font.family: Theme.sans
        font.pixelSize: 14
        selectByMouse: true
        clip: true
        echoMode: root.password && !root.showPassword ? TextInput.Password : TextInput.Normal
        passwordCharacter: "\u25cf"
        inputMethodHints: root.inputMethodHints
        onTextEdited: root.edited(text)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: root.placeholder
            color: Theme.mut
            font.family: Theme.sans
            font.pixelSize: 13
        }
    }

    Text {
        x: 0
        y: 58
        width: parent.width
        visible: root.error.length > 0
        text: root.error
        color: Theme.warn
        font.family: Theme.sans
        font.pixelSize: 10
        elide: Text.ElideRight
    }
}
