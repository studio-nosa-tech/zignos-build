import QtQuick
import "Theme.js" as Theme

Item {
    id: root
    property int value: 0
    implicitWidth: 150
    implicitHeight: 150

    Canvas {
        id: ring
        anchors.fill: parent
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            var cx = width / 2;
            var cy = height / 2;
            var r = Math.min(width, height) / 2 - 6;

            ctx.lineWidth = 9;
            ctx.lineCap = "round";
            ctx.strokeStyle = "#268b7cff";
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.stroke();

            var p = Math.max(0, Math.min(100, root.value)) / 100;
            if (p > 0) {
                ctx.strokeStyle = Theme.p2;
                ctx.shadowColor = Theme.p1;
                ctx.shadowBlur = 12;
                ctx.beginPath();
                ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * p);
                ctx.stroke();
            }
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.value + "%"
        color: Theme.tx
        font.family: Theme.brand
        font.pixelSize: 18
    }

    onValueChanged: ring.requestPaint()
    Component.onCompleted: ring.requestPaint()
}
