import QtQuick
import ".."

// Sparkline (Components.swift): a 1.6 px line over a fading fill of the same tint.
// "Collecting data…" until there are two values.
Item {
    id: spark
    property var values: []
    property color tint: Theme.orange
    property var range: null   // [lower, upper] or null for min…max
    onValuesChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Label {
        visible: spark.values.length < 2
        anchors.centerIn: parent
        text: I18n.tr("Collecting data…")
        size: 10.5
        color: Theme.faint
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const v = spark.values;
            if (v.length < 2 || width <= 0) return;
            const lower = spark.range ? spark.range[0] : Math.min(...v);
            const upper = spark.range ? spark.range[1] : Math.max(...v);
            const span = Math.max(upper - lower, 0.0001);
            const step = width / (v.length - 1);
            const pts = v.map((value, i) => ({ x: i * step, y: 2 + (1 - (Math.min(Math.max(value, lower), upper) - lower) / span) * (height - 4) }));
            const g = ctx.createLinearGradient(0, 0, 0, height);
            g.addColorStop(0, Theme.alpha(spark.tint, 0.35));
            g.addColorStop(1, Theme.alpha(spark.tint, 0));
            ctx.fillStyle = g;
            ctx.beginPath();
            ctx.moveTo(pts[0].x, height);
            for (const p of pts) ctx.lineTo(p.x, p.y);
            ctx.lineTo(pts[pts.length - 1].x, height);
            ctx.closePath();
            ctx.fill();
            ctx.strokeStyle = spark.tint;
            ctx.lineWidth = 1.6;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
            ctx.stroke();
        }
    }
}
