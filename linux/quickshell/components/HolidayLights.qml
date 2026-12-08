import QtQuick
import ".."

// HolidayLights (Shell/HolidayLights.swift): bulbs along the outline of the RailShape (not
// along the screen edge), a dark wire, one bulb in three resting; the lights "chase" one
// step every 1.2 s. Drawn in a Canvas larger than the shape, since the bulbs hang outside.
Item {
    id: lights
    property real flare: Theme.railFlare
    property real corner: Theme.railCorner
    property bool mirrored: false
    readonly property real overhang: 22
    readonly property var colors: [Qt.rgba(1, 0.23, 0.19, 1), Qt.rgba(0.2, 0.78, 0.35, 1), Qt.rgba(0.04, 0.52, 1, 1), Qt.rgba(1, 0.84, 0.04, 1), Qt.rgba(1, 0.58, 0, 1)]
    property int tick: 0

    Timer {
        interval: 1200
        running: lights.visible
        repeat: true
        onTriggered: { lights.tick++; canvas.requestPaint(); }
    }
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
    onCornerChanged: canvas.requestPaint()

    // The open outline (right-edge shape), sampled as a polyline.
    function outline(w, h) {
        const f = Math.min(flare, h / 4);
        const c = Math.max(0, Math.min(corner, w - f, (h - f * 2) / 2));
        const k = 0.5523, top = f, bottom = h - f;
        const pts = [];
        function cubic(p0, p1, p2, p3) {
            for (let i = 1; i <= 12; i++) {
                const t = i / 12, u = 1 - t;
                pts.push({ x: u*u*u*p0.x + 3*u*u*t*p1.x + 3*u*t*t*p2.x + t*t*t*p3.x,
                           y: u*u*u*p0.y + 3*u*u*t*p1.y + 3*u*t*t*p2.y + t*t*t*p3.y });
            }
        }
        pts.push({ x: w, y: 0 });
        cubic({ x: w, y: 0 }, { x: w, y: f * k }, { x: w - f * (1 - k), y: top }, { x: w - f, y: top });
        pts.push({ x: c, y: top });
        cubic({ x: c, y: top }, { x: c * (1 - k), y: top }, { x: 0, y: top + c * (1 - k) }, { x: 0, y: top + c });
        pts.push({ x: 0, y: bottom - c });
        cubic({ x: 0, y: bottom - c }, { x: 0, y: bottom - c * (1 - k) }, { x: c * (1 - k), y: bottom }, { x: c, y: bottom });
        pts.push({ x: w - f, y: bottom });
        cubic({ x: w - f, y: bottom }, { x: w - f * (1 - k), y: bottom }, { x: w, y: h - f * k }, { x: w, y: h });
        return pts;
    }

    Canvas {
        id: canvas
        x: -lights.overhang
        y: -lights.overhang
        width: lights.width + lights.overhang * 2
        height: lights.height + lights.overhang * 2
        transform: Scale { origin.x: canvas.width / 2; xScale: lights.mirrored ? -1 : 1 }
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const o = lights.overhang;
            const pts = lights.outline(lights.width, lights.height).map(p => ({ x: p.x + o, y: p.y + o }));
            if (pts.length < 2) return;
            ctx.strokeStyle = Qt.rgba(0.13, 0.2, 0.13, 1);
            ctx.lineWidth = 1.6;
            ctx.beginPath();
            ctx.moveTo(pts[0].x, pts[0].y);
            for (const p of pts) ctx.lineTo(p.x, p.y);
            ctx.stroke();

            // Bulbs every 23 px of arc length, skipping the ends on the screen edge.
            let acc = 11.5, index = 0;
            for (let i = 1; i < pts.length; i++) {
                const a = pts[i - 1], b = pts[i];
                const dx = b.x - a.x, dy = b.y - a.y, len = Math.hypot(dx, dy);
                if (len === 0) continue;
                let d = acc;
                while (d <= len) {
                    const t = d / len;
                    const px = a.x + dx * t, py = a.y + dy * t;
                    // Outward normal (left of the travel direction for this winding).
                    const nx = -dy / len, ny = dx / len;
                    if (px < canvas.width - o - 6) lights.bulb(ctx, px, py, nx, ny, index++);
                    d += 23;
                }
                acc = d - len;
            }
        }
    }

    function bulb(ctx, x, y, nx, ny, index) {
        const color = colors[index % colors.length];
        const lit = (index + tick) % 3 !== 0;
        const cx = x + nx * 7.5, cy = y + ny * 7.5;
        if (lit) {
            const g = ctx.createRadialGradient(cx, cy, 1, cx, cy, 10);
            g.addColorStop(0, Theme.alpha(color, 0.55));
            g.addColorStop(1, Theme.alpha(color, 0));
            ctx.fillStyle = g;
            ctx.beginPath(); ctx.arc(cx, cy, 10, 0, Math.PI * 2); ctx.fill();
        }
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate(Math.atan2(ny, nx) - Math.PI / 2);
        ctx.fillStyle = Qt.rgba(0.16, 0.26, 0.16, 1);
        ctx.fillRect(-2.2, -7.5, 4.4, 3.6);
        ctx.fillStyle = lit ? color : Theme.alpha(color, 0.35);
        ctx.beginPath(); ctx.ellipse(-3.4, -4.4, 6.8, 9.6); ctx.fill();
        if (lit) {
            ctx.fillStyle = Qt.rgba(1, 1, 1, 0.7);
            ctx.beginPath(); ctx.ellipse(-1.9, -2.6, 1.8, 2.8); ctx.fill();
        }
        ctx.restore();
    }
}
