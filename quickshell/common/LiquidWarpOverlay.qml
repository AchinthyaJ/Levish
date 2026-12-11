// Applies panel_warp.frag.qsb over a panel host item during LiquidPanelMotion's
// open/close transitions, and disables itself cleanly at rest for razor-sharp text.
import QtQuick
import "." as Pal

Item {
    id: root

    required property Item sourceItem
    required property var motion
    property real anchorX: 0.5
    property real anchorY: 0.0

    anchors.fill: parent
    visible: !!motion && motion.warpActive && width > 0 && height > 0
    enabled: false
    z: 20

    ShaderEffectSource {
        id: captured
        sourceItem: root.sourceItem
        live: root.visible
        hideSource: root.visible
        // Transient warp distortion does not need full HiDPI FBO fill; 0.65x cuts fragment & FBO bandwidth by ~58%.
        textureSize: Qt.size(Math.max(1, Math.round(root.width * 0.65)), Math.max(1, Math.round(root.height * 0.65)))
        smooth: true
        visible: false
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.visible
        readonly property var source: captured
        readonly property vector2d size: Qt.vector2d(width, height)
        readonly property vector2d anchor: Qt.vector2d(root.anchorX, root.anchorY)
        readonly property real wave: root.motion ? root.motion.wave : 0.0
        readonly property real warp: root.motion ? root.motion.warp : 0.0
        readonly property color ink: Pal.Palette.ink
        fragmentShader: Qt.resolvedUrl("panel_warp.frag.qsb")
    }
}
