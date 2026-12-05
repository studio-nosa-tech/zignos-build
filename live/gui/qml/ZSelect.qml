import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: root
    property string label: ""
    property var model: []
    property string value: ""
    property string placeholder: backend.tr("選択")
    signal selected(string v)

    implicitHeight: 58

    function labelFor(v) {
        for (var i = 0; i < root.model.length; ++i) {
            if (root.model[i].value === v)
                return root.model[i].label;
        }
        return v;
    }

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
        border.color: popup.visible ? Theme.p2 : Theme.ln

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 11
            anchors.right: arrow.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.value.length > 0 ? root.labelFor(root.value) : root.placeholder
            color: root.value.length > 0 ? Theme.tx : Theme.mut
            font.family: Theme.sans
            font.pixelSize: 13
            elide: Text.ElideRight
        }

        Text {
            id: arrow
            anchors.right: parent.right
            anchors.rightMargin: 11
            anchors.verticalCenter: parent.verticalCenter
            text: "\u25be"
            color: Theme.p2
            font.family: Theme.sans
            font.pixelSize: 12
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: popup.visible ? popup.close() : popup.open()
        }
    }

    Popup {
        id: popup
        parent: root
        x: 0
        y: 58
        width: root.width
        height: Math.min(260, Math.max(40, root.model.length * 32 + 8))
        padding: 0
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            color: "#0b0820"
            border.width: 1
            border.color: Theme.p2
        }

        contentItem: ListView {
            id: list
            width: popup.availableWidth
            height: popup.availableHeight
            model: root.model
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                width: list.width
                height: 32
                color: modelData.value === root.value ? "#337c6cff"
                       : mouse.containsMouse ? "#1a1438" : "transparent"

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 11
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: modelData.value === root.value ? "#ffffff" : Theme.tx
                    font.family: Theme.sans
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.value = modelData.value;
                        root.selected(modelData.value);
                        popup.close();
                    }
                }
            }
        }
    }
}
