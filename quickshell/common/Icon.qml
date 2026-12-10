// Modern stroked icons drawn on a 24x24 Canvas grid.
// Uses pure QtQuick Canvas (no external image-plugin dependencies) with balanced
// Lucide-inspired geometry and round-capped strokes so every icon stays sharp small.
import QtQuick

Canvas {
    id: icon
    property string kind: ""            // see branches in onPaint
    property string tint: "#f5f9fd"
    property real stroke: 1.85
    // SF Symbols-style hierarchical rendering: supporting parts (pins, ticks, pads)
    // are drawn at a reduced opacity so the primary silhouette carries the glyph.
    property bool hierarchical: false
    property real secondaryOpacity: 0.5

    width: 18; height: 18
    antialiasing: true
    onKindChanged: requestPaint()
    onTintChanged: requestPaint()
    onStrokeChanged: requestPaint()
    onHierarchicalChanged: requestPaint()
    onSecondaryOpacityChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const s = Math.min(width, height) / 24
        ctx.scale(s, s)
        ctx.strokeStyle = tint
        ctx.fillStyle = tint
        ctx.lineWidth = stroke
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        function rrect(x, y, w, h, r) {
            const rr = Math.min(r, w / 2, h / 2)
            ctx.beginPath()
            ctx.moveTo(x + rr, y)
            ctx.lineTo(x + w - rr, y)
            ctx.arcTo(x + w, y, x + w, y + rr, rr)
            ctx.lineTo(x + w, y + h - rr)
            ctx.arcTo(x + w, y + h, x + w - rr, y + h, rr)
            ctx.lineTo(x + rr, y + h)
            ctx.arcTo(x, y + h, x, y + h - rr, rr)
            ctx.lineTo(x, y + rr)
            ctx.arcTo(x, y, x + rr, y, rr)
            ctx.closePath()
        }
        function seg(x1, y1, x2, y2) {
            ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke()
        }
        function dot(x, y, r) {
            ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill()
        }
        function poly(pts, filled, softStroke) {
            ctx.beginPath()
            ctx.moveTo(pts[0][0], pts[0][1])
            for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
            ctx.closePath()
            if (filled) {
                ctx.fill()
                if (softStroke) {
                    const lw = ctx.lineWidth
                    ctx.lineWidth = softStroke
                    ctx.stroke()
                    ctx.lineWidth = lw
                }
            } else {
                ctx.stroke()
            }
        }
        function chevronTip(tx, ty, ang, size) {
            const spread = 0.68
            const x1 = tx - Math.cos(ang - spread) * size
            const y1 = ty - Math.sin(ang - spread) * size
            const x2 = tx - Math.cos(ang + spread) * size
            const y2 = ty - Math.sin(ang + spread) * size
            ctx.beginPath()
            ctx.moveTo(x1, y1); ctx.lineTo(tx, ty); ctx.lineTo(x2, y2)
            ctx.stroke()
        }
        function maskedSlash(x1, y1, x2, y2) {
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            ctx.lineWidth = stroke * 2.15
            ctx.beginPath(); ctx.moveTo(x1, y1); ctx.lineTo(x2, y2); ctx.stroke()
            ctx.restore()
            seg(x1, y1, x2, y2)
        }
        function speakerPath() {
            ctx.beginPath()
            ctx.moveTo(3.5, 9.6)
            ctx.lineTo(6.6, 9.6)
            ctx.lineTo(10.8, 5.8)
            ctx.quadraticCurveTo(11.8, 5.0, 11.8, 6.2)
            ctx.lineTo(11.8, 17.8)
            ctx.quadraticCurveTo(11.8, 19.0, 10.8, 18.2)
            ctx.lineTo(6.6, 14.4)
            ctx.lineTo(3.5, 14.4)
            ctx.quadraticCurveTo(2.4, 14.4, 2.4, 13.3)
            ctx.lineTo(2.4, 10.7)
            ctx.quadraticCurveTo(2.4, 9.6, 3.5, 9.6)
            ctx.closePath()
        }

        // Secondary layer: applied to supporting parts only when hierarchical is on.
        function secondary(draw) {
            const a = ctx.globalAlpha
            if (hierarchical) ctx.globalAlpha = a * secondaryOpacity
            draw()
            ctx.globalAlpha = a
        }

        // Speaker outline, or a filled body when hierarchical (SF `speaker.wave.2.fill` style).
        function speakerBody() {
            speakerPath()
            if (hierarchical) ctx.fill()
            ctx.stroke()
        }

        if (kind === "cpu") {
            // SF Symbols `cpu.fill` language: squircle body, negative-space ring, solid core,
            // round-capped pins as the secondary layer.
            rrect(4.5, 4.5, 15, 15, 3.9); ctx.fill()
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            rrect(7.5, 7.5, 9, 9, 2.2); ctx.fill()
            ctx.restore()
            rrect(9.6, 9.6, 4.8, 4.8, 1.2); ctx.fill()
            secondary(() => {
                const lw = ctx.lineWidth; ctx.lineWidth = 2.1
                for (const p of [8.25, 12, 15.75]) {
                    seg(p, 1.9, p, 4.4)
                    seg(p, 19.6, p, 22.1)
                    seg(1.9, p, 4.4, p)
                    seg(19.6, p, 22.1, p)
                }
                ctx.lineWidth = lw
            })
        } else if (kind === "ram") {
            // Memory stick, read at a glance: long module, chip cells, gold contacts underneath.
            rrect(2.0, 5.6, 20.0, 10.6, 2.0); ctx.fill()
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            for (const x of [5.0, 9.6, 14.2]) {
                rrect(x, 8.6, 3.4, 4.6, 0.9); ctx.fill()
            }
            ctx.restore()
            secondary(() => {
                const lw = ctx.lineWidth; ctx.lineWidth = 1.9
                for (const x of [4.6, 7.5, 10.4, 13.3, 16.2, 19.1]) {
                    seg(x, 16.2, x, 19.6)
                }
                ctx.lineWidth = lw
            })
        } else if (kind === "gpu") {
            // Graphics card, read at a glance: card body, two fans, contacts along the bottom edge.
            rrect(2.0, 5.2, 20.0, 12.2, 2.4); ctx.fill()
            // Each fan: a cut-out housing with three solid blades, so it reads as a fan, not a face.
            function fan(cx, cy) {
                ctx.save()
                ctx.globalCompositeOperation = "destination-out"
                ctx.beginPath(); ctx.arc(cx, cy, 3.6, 0, Math.PI * 2); ctx.fill()
                ctx.restore()
                const lw = ctx.lineWidth; ctx.lineWidth = 1.6
                for (let i = 0; i < 3; i++) {
                    const a = i * Math.PI * 2 / 3 - Math.PI / 2
                    seg(cx, cy, cx + Math.cos(a) * 2.7, cy + Math.sin(a) * 2.7)
                }
                ctx.lineWidth = lw
            }
            fan(7.8, 11.3)
            fan(16.2, 11.3)
            secondary(() => {
                for (const x of [4.6, 8.0, 11.4, 14.8]) {
                    rrect(x, 18.4, 2.4, 2.4, 0.9); ctx.fill()
                }
            })
        } else if (kind === "drive") {
            rrect(4.2, 3, 15.6, 18, 2.8); ctx.stroke()
            ctx.beginPath(); ctx.arc(12, 10, 4.1, 0, Math.PI * 2); ctx.stroke()
            dot(12, 10, 1.2)
            seg(7.5, 17.6, 12.5, 17.6)
            dot(16.5, 17.6, 1.0)
        } else if (kind === "network") {
            seg(7.5, 18.5, 7.5, 5.5)
            chevronTip(7.5, 5.5, -Math.PI / 2, 3.8)
            seg(16.5, 5.5, 16.5, 18.5)
            chevronTip(16.5, 18.5, Math.PI / 2, 3.8)
        } else if (kind === "logout") {
            ctx.beginPath()
            ctx.moveTo(10, 20.5)
            ctx.lineTo(5.5, 20.5)
            ctx.quadraticCurveTo(3.5, 20.5, 3.5, 18.5)
            ctx.lineTo(3.5, 5.5)
            ctx.quadraticCurveTo(3.5, 3.5, 5.5, 3.5)
            ctx.lineTo(10, 3.5)
            ctx.stroke()
            seg(10, 12, 20.5, 12)
            chevronTip(20.5, 12, 0, 4.2)
        } else if (kind === "thermo") {
            // Solid thermometer to match the filled CPU/RAM/GPU glyphs: tube and bulb as one
            // silhouette, a negative-space mercury column, secondary tick marks.
            const lw = ctx.lineWidth
            ctx.beginPath()
            ctx.moveTo(8.9, 13.6)
            ctx.lineTo(8.9, 4.6)
            ctx.arc(11.4, 4.6, 2.5, Math.PI, 0, false)
            ctx.lineTo(13.9, 13.6)
            ctx.arc(11.4, 17.3, 4.4, -Math.PI / 3.1, Math.PI + Math.PI / 3.1, false)
            ctx.closePath()
            ctx.fill()
            ctx.save()
            ctx.globalCompositeOperation = "destination-out"
            ctx.lineWidth = 1.7
            seg(11.4, 8.4, 11.4, 14.6)
            ctx.restore()
            secondary(() => {
                const w = ctx.lineWidth; ctx.lineWidth = 2.0
                seg(16.4, 6.6, 19.6, 6.6)
                seg(16.4, 10.4, 18.8, 10.4)
                ctx.lineWidth = w
            })
            ctx.lineWidth = lw
        } else if (kind === "wifi" || kind === "wifiOff") {
            // Apple SF Symbols `wifi`: bold rounded bands + solid wedge droplet base
            const lw = ctx.lineWidth
            ctx.lineWidth = Math.max(lw, 2.35)
            const a0 = -Math.PI * 0.74, a1 = -Math.PI * 0.26, cy = 19.2
            // Outer band is the supporting layer when hierarchical.
            secondary(() => { ctx.beginPath(); ctx.arc(12, cy, 13.6, a0, a1); ctx.stroke() })
            ctx.beginPath(); ctx.arc(12, cy, 8.6, a0, a1); ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(12, cy)
            ctx.arc(12, cy, 3.5, a0, a1, false)
            ctx.closePath()
            ctx.fill()
            ctx.lineWidth = 1.2
            ctx.stroke()
            ctx.lineWidth = lw
            if (kind === "wifiOff") maskedSlash(3.5, 3.5, 20.5, 20.5)
        } else if (kind === "volume") {
            // Hierarchical: filled speaker body, outer wave is the supporting layer.
            speakerBody()
            ctx.beginPath(); ctx.arc(12.2, 12, 4.3, -0.78, 0.78); ctx.stroke()
            secondary(() => { ctx.beginPath(); ctx.arc(12.2, 12, 8.2, -0.72, 0.72); ctx.stroke() })
        } else if (kind === "volLow") {
            speakerBody()
            ctx.beginPath(); ctx.arc(12.2, 12, 4.5, -0.78, 0.78); ctx.stroke()
        } else if (kind === "mute") {
            speakerBody()
            seg(16, 9.5, 20.8, 14.3); seg(20.8, 9.5, 16, 14.3)
        } else if (kind === "bolt") {
            poly([[13.4, 2.8], [5.6, 13.4], [11.4, 13.4], [10.6, 21.2], [18.4, 10.4], [12.6, 10.4]], true, 1.0)
        } else if (kind === "battery") {
            rrect(2.5, 6.5, 16.5, 11, 2.6); ctx.stroke()
            rrect(5.2, 9.2, 8.6, 5.6, 1.1); ctx.fill()
            seg(21, 10, 21, 14)
        } else if (kind === "bluetooth") {
            // Symmetric 45-degree Bluetooth rune crossing cleanly at (12, 12)
            const lw = ctx.lineWidth
            if (hierarchical) {
                ctx.lineWidth = Math.max(lw, 2.05)
                secondary(() => {
                    seg(7.4, 7.6, 12, 12)
                    seg(7.4, 16.4, 12, 12)
                })
                ctx.beginPath()
                ctx.moveTo(12, 12)
                ctx.lineTo(16.6, 16.4)
                ctx.lineTo(12, 21)
                ctx.lineTo(12, 3)
                ctx.lineTo(16.6, 7.6)
                ctx.lineTo(12, 12)
                ctx.stroke()
                ctx.lineWidth = lw
            } else {
                ctx.beginPath()
                ctx.moveTo(7.5, 7.5)
                ctx.lineTo(16.5, 16.5)
                ctx.lineTo(12, 21)
                ctx.lineTo(12, 3)
                ctx.lineTo(16.5, 7.5)
                ctx.lineTo(7.5, 16.5)
                ctx.stroke()
            }
        } else if (kind === "sun") {
            if (hierarchical) {
                ctx.beginPath(); ctx.arc(12, 12, 4.6, 0, Math.PI * 2); ctx.fill()
                secondary(() => {
                    const lw = ctx.lineWidth; ctx.lineWidth = Math.max(lw, 2.15)
                    for (let i = 0; i < 8; i++) {
                        const a = i * Math.PI / 4
                        seg(12 + Math.cos(a) * 7.4, 12 + Math.sin(a) * 7.4, 12 + Math.cos(a) * 10.0, 12 + Math.sin(a) * 10.0)
                    }
                    ctx.lineWidth = lw
                })
            } else {
                ctx.beginPath(); ctx.arc(12, 12, 4, 0, Math.PI * 2); ctx.stroke()
                for (let i = 0; i < 8; i++) {
                    const a = i * Math.PI / 4
                    seg(12 + Math.cos(a) * 7.2, 12 + Math.sin(a) * 7.2, 12 + Math.cos(a) * 9.6, 12 + Math.sin(a) * 9.6)
                }
            }
        } else if (kind === "lock") {
            if (hierarchical) {
                secondary(() => {
                    const lw = ctx.lineWidth; ctx.lineWidth = Math.max(lw, 2.1)
                    ctx.beginPath()
                    ctx.moveTo(8.1, 10.4); ctx.lineTo(8.1, 7.5)
                    ctx.arc(12, 7.5, 3.9, Math.PI, 2 * Math.PI)
                    ctx.lineTo(15.9, 10.4)
                    ctx.stroke()
                    ctx.lineWidth = lw
                })
                rrect(4.6, 10.2, 14.8, 10.8, 3.2); ctx.fill()
                ctx.save()
                ctx.globalCompositeOperation = "destination-out"
                dot(12, 14.9, 1.45)
                ctx.lineWidth = 1.6
                seg(12, 15.6, 12, 17.8)
                ctx.restore()
            } else {
                rrect(4.8, 10.6, 14.4, 10.2, 2.8); ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(8.3, 10.6); ctx.lineTo(8.3, 7.6)
                ctx.arc(12, 7.6, 3.7, Math.PI, 2 * Math.PI)
                ctx.lineTo(15.7, 10.6)
                ctx.stroke()
                dot(12, 15.6, 1.2)
            }
        } else if (kind === "moon") {
            const px = 12 + 8.2 * Math.cos(0.68), py = 12 + 8.2 * Math.sin(0.68)
            const ir = Math.hypot(px - 17.2, py - 12), ia = Math.atan2(py - 12, px - 17.2)
            ctx.beginPath()
            ctx.arc(12, 12, 8.2, 0.68, 2 * Math.PI - 0.68, false)
            ctx.arc(17.2, 12, ir, -ia, ia - 2 * Math.PI, true)
            ctx.closePath()
            if (hierarchical) ctx.fill()
            else ctx.stroke()
        } else if (kind === "power") {
            const lw = ctx.lineWidth
            if (hierarchical) ctx.lineWidth = Math.max(lw, 2.3)
            ctx.beginPath()
            ctx.arc(12, 12.8, 7.8, -Math.PI / 2 + 0.56, -Math.PI / 2 - 0.56 + 2 * Math.PI, false)
            ctx.stroke()
            secondary(() => seg(12, 2.8, 12, 11.4))
            ctx.lineWidth = lw
        } else if (kind === "restart" || kind === "refresh") {
            const r = 7.6, lw = ctx.lineWidth
            if (hierarchical) ctx.lineWidth = Math.max(lw, 2.25)
            ctx.beginPath()
            ctx.arc(12, 12, r, -Math.PI * 0.42, Math.PI * 1.28, false)
            ctx.stroke()
            const tipAng = -Math.PI * 0.42
            const tx = 12 + Math.cos(tipAng) * r
            const ty = 12 + Math.sin(tipAng) * r
            const dir = tipAng - Math.PI * 0.5 + 0.22
            // Filled rounded triangle arrowhead for a crisp modern look
            poly([
                [tx + Math.cos(dir) * 2.2, ty + Math.sin(dir) * 2.2],
                [tx - Math.cos(dir - 0.72) * 4.4, ty - Math.sin(dir - 0.72) * 4.4],
                [tx - Math.cos(dir + 0.72) * 4.4, ty - Math.sin(dir + 0.72) * 4.4]
            ], true, 1.1)
            ctx.lineWidth = lw
        } else if (kind === "gear") {
            const teeth = 8, rOut = 9.7, rIn = 7.1
            ctx.beginPath()
            for (let i = 0; i < teeth; i++) {
                const base = i * (Math.PI * 2 / teeth)
                const step = (Math.PI * 2 / teeth) / 4
                const a0 = base - step * 0.85
                const a1 = base - step * 0.42
                const a2 = base + step * 0.42
                const a3 = base + step * 0.85
                const aMid = base + step * 2
                if (i === 0) ctx.moveTo(12 + Math.cos(a0) * rIn, 12 + Math.sin(a0) * rIn)
                else ctx.lineTo(12 + Math.cos(a0) * rIn, 12 + Math.sin(a0) * rIn)
                ctx.lineTo(12 + Math.cos(a1) * rOut, 12 + Math.sin(a1) * rOut)
                ctx.lineTo(12 + Math.cos(a2) * rOut, 12 + Math.sin(a2) * rOut)
                ctx.lineTo(12 + Math.cos(a3) * rIn, 12 + Math.sin(a3) * rIn)
                ctx.arc(12, 12, rIn, a3, aMid - step * 0.85, false)
            }
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath(); ctx.arc(12, 12, 3.1, 0, Math.PI * 2); ctx.stroke()
        } else if (kind === "image") {
            rrect(3.2, 4, 17.6, 16, 2.8); ctx.stroke()
            dot(8.5, 9.2, 1.5)
            ctx.beginPath()
            ctx.moveTo(4.2, 18.2)
            ctx.lineTo(9.2, 13.4)
            ctx.quadraticCurveTo(10.2, 12.5, 11.2, 13.5)
            ctx.lineTo(13.6, 16)
            ctx.lineTo(15.6, 14)
            ctx.quadraticCurveTo(16.6, 13.1, 17.6, 14.1)
            ctx.lineTo(20.2, 17.2)
            ctx.stroke()
        } else if (kind === "folder") {
            ctx.beginPath()
            ctx.moveTo(3, 6.2)
            ctx.quadraticCurveTo(3, 4.4, 4.8, 4.4)
            ctx.lineTo(9.2, 4.4)
            ctx.lineTo(11.3, 7)
            ctx.lineTo(19.2, 7)
            ctx.quadraticCurveTo(21, 7, 21, 8.8)
            ctx.lineTo(21, 17.6)
            ctx.quadraticCurveTo(21, 19.4, 19.2, 19.4)
            ctx.lineTo(4.8, 19.4)
            ctx.quadraticCurveTo(3, 19.4, 3, 17.6)
            ctx.closePath()
            ctx.stroke()
        } else if (kind === "check") {
            ctx.beginPath(); ctx.moveTo(4.5, 12.5); ctx.lineTo(9.5, 17.5); ctx.lineTo(19.8, 6.5); ctx.stroke()
        } else if (kind === "search") {
            ctx.beginPath(); ctx.arc(10.5, 10.5, 6.2, 0, Math.PI * 2); ctx.stroke()
            seg(15.1, 15.1, 20.2, 20.2)
        } else if (kind === "grid") {
            for (const y of [3.8, 13.6])
                for (const x of [3.8, 13.6]) {
                    rrect(x, y, 6.6, 6.6, 1.8)
                    ctx.stroke()
                }
        } else if (kind === "list") {
            for (const y of [7, 12, 17]) {
                dot(4.8, y, 1.25)
                seg(8.8, y, 19.8, y)
            }
        } else if (kind === "play") {
            poly([[7.5, 5.4], [18.5, 12], [7.5, 18.6]], true, 1.4)
        } else if (kind === "pause") {
            rrect(6.8, 5.5, 3.6, 13, 1.4); ctx.fill()
            rrect(13.6, 5.5, 3.6, 13, 1.4); ctx.fill()
        } else if (kind === "prev") {
            rrect(4.2, 5.8, 2.4, 12.4, 1.1); ctx.fill()
            poly([[18.2, 6.2], [8.8, 12], [18.2, 17.8]], true, 1.3)
        } else if (kind === "next") {
            poly([[5.8, 6.2], [15.2, 12], [5.8, 17.8]], true, 1.3)
            rrect(17.4, 5.8, 2.4, 12.4, 1.1); ctx.fill()
        } else if (kind === "close") {
            seg(6.2, 6.2, 17.8, 17.8); seg(17.8, 6.2, 6.2, 17.8)
        } else if (kind === "note") {
            ctx.beginPath(); ctx.arc(8.2, 17.2, 2.8, 0, Math.PI * 2)
            if (hierarchical) ctx.fill(); else ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(11, 17.2); ctx.lineTo(11, 5.2); ctx.lineTo(18.2, 7.2); ctx.lineTo(18.2, 10.2)
            ctx.stroke()
        } else if (kind === "down") {
            seg(12, 4.5, 12, 19)
            chevronTip(12, 19, Math.PI / 2, 5.0)
        } else if (kind === "up") {
            seg(12, 19.5, 12, 5)
            chevronTip(12, 5, -Math.PI / 2, 5.0)
        } else if (kind === "arrowRight") {
            seg(4.5, 12, 19.5, 12)
            chevronTip(19.5, 12, 0, 4.8)
        } else if (kind === "apps") {
            for (const y of [3.2, 9.8, 16.4])
                for (const x of [3.2, 9.8, 16.4]) {
                    rrect(x, y, 4.4, 4.4, 1.4); ctx.fill()
                }
        } else if (kind === "plus") {
            seg(12, 5, 12, 19)
            seg(5, 12, 19, 12)
        } else if (kind === "trash") {
            seg(4.5, 6.2, 19.5, 6.2)
            ctx.beginPath()
            ctx.moveTo(9, 6.2); ctx.lineTo(9, 4.5)
            ctx.quadraticCurveTo(9, 3.6, 10, 3.6)
            ctx.lineTo(14, 3.6)
            ctx.quadraticCurveTo(15, 3.6, 15, 4.5)
            ctx.lineTo(15, 6.2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(6.2, 6.2)
            ctx.lineTo(7.4, 18.6)
            ctx.quadraticCurveTo(7.6, 20.2, 9.2, 20.2)
            ctx.lineTo(14.8, 20.2)
            ctx.quadraticCurveTo(16.4, 20.2, 16.6, 18.6)
            ctx.lineTo(17.8, 6.2)
            ctx.closePath()
            ctx.stroke()
            seg(10.2, 9.8, 10.4, 16.8)
            seg(13.8, 9.8, 13.6, 16.8)
        } else if (kind === "shuffle") {
            seg(3.5, 7, 7.5, 7); seg(7.5, 7, 16.5, 17); seg(16.5, 17, 20.2, 17)
            chevronTip(20.2, 17, 0, 3.4)
            seg(3.5, 17, 7.5, 17); seg(7.5, 17, 10.6, 13.5)
            seg(13.4, 10.5, 16.5, 7); seg(16.5, 7, 20.2, 7)
            chevronTip(20.2, 7, 0, 3.4)
        } else if (kind === "palette") {
            ctx.beginPath()
            ctx.arc(12, 12, 8.8, 0.35, Math.PI * 1.82, false)
            ctx.quadraticCurveTo(16.2, 13.6, 15.2, 15.8)
            ctx.quadraticCurveTo(14.2, 17.8, 16.6, 19.2)
            ctx.quadraticCurveTo(19.6, 18.5, 20.4, 14.8)
            ctx.closePath()
            ctx.stroke()
            dot(8.2, 9.2, 1.1)
            dot(12.2, 7.4, 1.1)
            dot(16.0, 9.6, 1.1)
            dot(7.8, 13.6, 1.1)
        } else if (kind === "topbar") {
            rrect(3.2, 4, 17.6, 16, 2.8); ctx.stroke()
            seg(3.4, 9.2, 20.6, 9.2)
        } else if (kind === "dock") {
            rrect(3.2, 4, 17.6, 16, 2.8); ctx.stroke()
            rrect(6, 14.6, 12, 2.8, 1.4); ctx.stroke()
        } else if (kind === "bell" || kind === "bellOff") {
            ctx.beginPath()
            ctx.moveTo(5, 16.5)
            ctx.quadraticCurveTo(6.4, 15, 6.4, 10.5)
            ctx.arc(12, 10.5, 5.6, Math.PI, 0, false)
            ctx.quadraticCurveTo(17.6, 15, 19, 16.5)
            ctx.closePath()
            if (hierarchical) {
                ctx.fill()
                secondary(() => {
                    ctx.beginPath(); ctx.arc(12, 18.8, 1.9, 0.15, Math.PI - 0.15, false); ctx.stroke()
                })
            } else {
                ctx.stroke()
                ctx.beginPath(); ctx.arc(12, 18.8, 1.9, 0.15, Math.PI - 0.15, false); ctx.stroke()
            }
            if (kind === "bellOff") maskedSlash(3.5, 3.5, 20.5, 20.5)
        } else if (kind === "sliders") {
            seg(3.5, 7, 20.5, 7); dot(9, 7, 2.0)
            seg(3.5, 12, 20.5, 12); dot(15.5, 12, 2.0)
            seg(3.5, 17, 20.5, 17); dot(10.5, 17, 2.0)
        } else if (kind === "clipboard") {
            rrect(5, 5.2, 14, 16, 2.6); ctx.stroke()
            rrect(8.5, 3, 7, 3.5, 1.2); ctx.stroke()
            seg(8.5, 11.2, 15.5, 11.2)
            seg(8.5, 15.2, 13.5, 15.2)
        } else if (kind === "keyboard") {
            rrect(2.8, 5.5, 18.4, 13, 2.6); ctx.stroke()
            for (const x of [6.2, 9.8, 13.4, 17]) dot(x, 9.5, 0.9)
            for (const x of [7.2, 10.8, 14.4]) dot(x, 12.6, 0.9)
            seg(8, 15.4, 16, 15.4)
        } else if (kind === "display") {
            rrect(2.8, 4, 18.4, 12.5, 2.4); ctx.stroke()
            seg(12, 16.5, 12, 20)
            seg(8, 20, 16, 20)
        } else if (kind === "info") {
            ctx.beginPath(); ctx.arc(12, 12, 9, 0, Math.PI * 2); ctx.stroke()
            dot(12, 8.1, 1.05)
            seg(12, 11.4, 12, 16.4)
        } else if (kind === "eye" || kind === "eyeOff") {
            ctx.beginPath()
            ctx.moveTo(2.5, 12)
            ctx.quadraticCurveTo(12, 4.2, 21.5, 12)
            ctx.quadraticCurveTo(12, 19.8, 2.5, 12)
            ctx.closePath()
            ctx.stroke()
            ctx.beginPath(); ctx.arc(12, 12, 3, 0, Math.PI * 2); ctx.stroke()
            if (kind === "eyeOff") maskedSlash(4, 4.5, 20, 19.5)
        } else if (kind === "cloud") {
            ctx.beginPath()
            ctx.moveTo(7.2, 18)
            ctx.arc(7.4, 14.4, 3.6, Math.PI / 2, Math.PI * 1.48, false)
            ctx.arc(12.2, 10.5, 4.6, Math.PI * 1.05, Math.PI * 1.92, false)
            ctx.arc(16.8, 14.2, 3.8, -Math.PI / 2.2, Math.PI / 2, false)
            ctx.closePath()
            ctx.stroke()
        } else if (kind === "rain") {
            ctx.beginPath()
            ctx.moveTo(7.2, 15)
            ctx.arc(7.4, 11.6, 3.4, Math.PI / 2, Math.PI * 1.48, false)
            ctx.arc(12.2, 8, 4.3, Math.PI * 1.05, Math.PI * 1.92, false)
            ctx.arc(16.6, 11.4, 3.6, -Math.PI / 2.2, Math.PI / 2, false)
            ctx.closePath()
            ctx.stroke()
            seg(8.5, 18, 7.5, 20.5)
            seg(12.5, 18, 11.5, 20.5)
            seg(16.5, 18, 15.5, 20.5)
        } else if (kind === "snow") {
            seg(12, 4, 12, 20)
            seg(5, 8, 19, 16)
            seg(19, 8, 5, 16)
            dot(12, 12, 1.3)
        }
    }
}
