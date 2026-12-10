// The silhouette of a drop-down panel that grows out of the bar/island. The joining edge
// sits flush against the bar and flares outward through concave fillets so the panel reads
// as one continuous glass surface with the bar.
import QtQuick

Canvas {
    id: drop
    property real fillet: 14
    property real radius: 26
    property color fillColor: "#16262e"
    property color edgeColor: "#2f4f5b"
    property color morphColor: fillColor
    property bool inverted: false

    onFilletChanged: requestPaint()
    onRadiusChanged: requestPaint()
    onFillColorChanged: requestPaint()
    onEdgeColorChanged: requestPaint()
    onMorphColorChanged: requestPaint()
    onInvertedChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const W = width, H = height
        if (W <= 0 || H <= 0) return

        const F = Math.max(0, fillet)
        const R = Math.max(0, Math.min(radius, H - F, W / 2))
        const x0 = F, x1 = W - F

        function rgbaStr(c) {
            return "rgba(" + Math.round(c.r * 255) + ","
                 + Math.round(c.g * 255) + ","
                 + Math.round(c.b * 255) + ","
                 + c.a.toFixed(4) + ")"
        }

        ctx.beginPath()
        if (!inverted) {
            ctx.moveTo(0, 0)
            ctx.quadraticCurveTo(x0, 0, x0, F)
            ctx.lineTo(x0, H - R)
            ctx.arcTo(x0, H, x0 + R, H, R)
            ctx.lineTo(x1 - R, H)
            ctx.arcTo(x1, H, x1, H - R, R)
            ctx.lineTo(x1, F)
            ctx.quadraticCurveTo(x1, 0, W, 0)
        } else {
            ctx.moveTo(0, H)
            ctx.quadraticCurveTo(x0, H, x0, H - F)
            ctx.lineTo(x0, R)
            ctx.arcTo(x0, 0, x0 + R, 0, R)
            ctx.lineTo(x1 - R, 0)
            ctx.arcTo(x1, 0, x1, R, R)
            ctx.lineTo(x1, H - F)
            ctx.quadraticCurveTo(x1, H, W, H)
        }
        ctx.closePath()
        ctx.fillStyle = rgbaStr(fillColor)
        ctx.fill()

        // Hairline outline starting along the concave fillets so it flows out of the bar's edge.
        ctx.beginPath()
        if (!inverted) {
            ctx.moveTo(0, 0.5)
            ctx.quadraticCurveTo(x0, 0.5, x0, F)
            ctx.lineTo(x0, H - R)
            ctx.arcTo(x0, H, x0 + R, H, R)
            ctx.lineTo(x1 - R, H)
            ctx.arcTo(x1, H, x1, H - R, R)
            ctx.lineTo(x1, F)
            ctx.quadraticCurveTo(x1, 0.5, W, 0.5)
        } else {
            ctx.moveTo(0, H - 0.5)
            ctx.quadraticCurveTo(x0, H - 0.5, x0, H - F)
            ctx.lineTo(x0, R)
            ctx.arcTo(x0, 0, x0 + R, 0, R)
            ctx.lineTo(x1 - R, 0)
            ctx.arcTo(x1, 0, x1, R, R)
            ctx.lineTo(x1, H - F)
            ctx.quadraticCurveTo(x1, H - 0.5, W, H - 0.5)
        }
        ctx.strokeStyle = rgbaStr(edgeColor)
        ctx.lineWidth = 1
        ctx.stroke()
    }
}
