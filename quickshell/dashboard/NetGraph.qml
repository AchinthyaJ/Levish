// Download history as a smooth line + soft gradient fill, sampled continuously.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Canvas {
    id: graph
    property real value: 0
    property var samples: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    function pushSample() {
        const next = samples.slice()
        next.push(Math.max(0, graph.value))
        if (next.length > 60) next.shift()
        samples = next
        requestPaint()
    }

    onValueChanged: pushSample()

    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: graph.pushSample()
    }

    // The line follows the live accent; a canvas only repaints when asked.
    readonly property color lineColor: Pal.Palette.accent
    onLineColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (width <= 0 || height <= 0 || samples.length < 2) return
        const peak = Math.max(0.05, Math.max.apply(null, samples) * 1.15)
        const baseY = height - 2
        const spanY = Math.max(2, height - 6)

        // Subtle gradient area under the waveform
        ctx.beginPath()
        for (let i = 0; i < samples.length; i++) {
            const x = i / (samples.length - 1) * width
            const y = baseY - (samples[i] / peak) * spanY
            if (i === 0) ctx.moveTo(x, y)
            else {
                const px = (i - 1) / (samples.length - 1) * width
                const py = baseY - (samples[i - 1] / peak) * spanY
                const mx = (px + x) / 2
                ctx.bezierCurveTo(mx, py, mx, y, x, y)
            }
        }
        ctx.lineTo(width, height)
        ctx.lineTo(0, height)
        ctx.closePath()
        const grad = ctx.createLinearGradient(0, 0, 0, height)
        grad.addColorStop(0.0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.24))
        grad.addColorStop(1.0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.02))
        ctx.fillStyle = grad
        ctx.fill()

        // Smooth foreground curve
        ctx.strokeStyle = graph.lineColor
        ctx.lineWidth = 1.7
        ctx.lineCap = "round"
        ctx.beginPath()
        for (let i = 0; i < samples.length; i++) {
            const x = i / (samples.length - 1) * width
            const y = baseY - (samples[i] / peak) * spanY
            if (i === 0) ctx.moveTo(x, y)
            else {
                const px = (i - 1) / (samples.length - 1) * width
                const py = baseY - (samples[i - 1] / peak) * spanY
                const mx = (px + x) / 2
                ctx.bezierCurveTo(mx, py, mx, y, x, y)
            }
        }
        ctx.stroke()
    }
}
