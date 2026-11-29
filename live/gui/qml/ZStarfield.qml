import QtQuick

Canvas {
    id: root
    property var stars: []

    function resetStars() {
        if (width <= 0 || height <= 0) {
            stars = [];
            return;
        }
        var list = [];
        for (var i = 0; i < 110; ++i) {
            list.push({
                x: Math.random() * width,
                y: Math.random() * height,
                r: Math.random() * 1.2 + 0.2,
                p: Math.random() * 6.28
            });
        }
        stars = list;
    }

    onWidthChanged: resetStars()
    onHeightChanged: resetStars()
    Component.onCompleted: resetStars()

    Timer {
        interval: 90
        running: true
        repeat: true
        onTriggered: root.requestPaint()
    }

    onPaint: {
        var ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);

        var glow = ctx.createRadialGradient(width * 0.5, height * 1.12, 0,
                                            width * 0.5, height * 1.12, height * 0.98);
        glow.addColorStop(0, "#2a1d6e");
        glow.addColorStop(0.45, "#0d0a24");
        glow.addColorStop(1, "#05040a");
        ctx.fillStyle = glow;
        ctx.fillRect(0, 0, width, height);

        var t = Date.now();
        for (var i = 0; i < stars.length; ++i) {
            var s = stars[i];
            ctx.globalAlpha = 0.35 + 0.35 * Math.sin(t / 900 + s.p);
            ctx.fillStyle = "#cfc6ff";
            ctx.beginPath();
            ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2);
            ctx.fill();
        }
        ctx.globalAlpha = 1;
    }
}
