// Clear Liquid Glass edge treatment for a glass surface: a bright rim, a specular streak and a top
// sheen, drawn by glass.frag (compiled to glass.frag.qsb). The body is clear; the compositor's
// backdrop blur supplies the frost. Place it as the FIRST child of the surface so content draws
// above it. Renders nothing unless `active` (Liquid Glass mode) is set.
//
// Self-contained motion, with zero wiring from callers:
//   - The light direction drifts in a slow, continuous loop, so the glass never looks static —
//     a living shimmer, like light moving across a real curved surface.
//   - A HoverHandler over the surface springs the highlight brighter while the mouse is over it,
//     and eases back on exit. This never risks a flare: the shader's hard 0.4 alpha ceiling applies
//     before and after the boost, so a hover can only make the edge pop harder within the same safe
//     range, never wash the surface white.
import QtQuick
import "Theme.js" as Theme
import "." as Pal

ShaderEffect {
    id: root

    // Must match the radius of the surface it sits in.
    property real radius: 22
    // Set from the caller: Pal.Palette.liquidGlass.
    property bool active: false
    // Highlight colour (Palette.ink), so light and dark palettes both get a visible edge.
    property color ink: "#ffffff"
    property real rimStrength: 1.0
    property real sheenStrength: 1.0
    // Controls (buttons, groups) hover-boost; GlassCard stays still under the pointer.
    property bool interactive: true
    // Continuous light drift is opt-in; keeping it off at rest avoids 60+ FPS idle shader repaints.
    property bool live: false
    readonly property bool motionOn: !(Pal.Palette.store && Pal.Palette.store.reducedMotion)

    anchors.fill: parent
    visible: active

    // Shader uniforms: the names must match the uniform block in glass.frag.
    readonly property vector2d size: Qt.vector2d(width, height)

    // ── Idle shimmer: the light direction drifts slowly when live. ─────────────────────────────
    property real lightAngle: 3.9  // radians; matches the old fixed top-left direction at rest
    NumberAnimation on lightAngle {
        running: root.active && root.visible && root.live && root.motionOn
        loops: Animation.Infinite
        from: 3.9
        to: 3.9 + 2 * Math.PI
        duration: 14000
    }

    // ── Hover boost: springs up while the pointer is over an interactive control. ─────────────
    property bool hovered: false
    property real boost: 1.0
    HoverHandler {
        id: hover
        target: parent
        enabled: root.active && root.interactive
    }
    states: State {
        name: "hovered"
        when: root.hovered || hover.hovered
        PropertyChanges { root.boost: 1.2 }
    }
    transitions: [
        Transition {
            to: "hovered"
            enabled: root.motionOn
            SpringAnimation { property: "boost"; spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping; epsilon: 0.005 }
        },
        Transition {
            from: "hovered"
            enabled: root.motionOn
            SpringAnimation { property: "boost"; spring: Theme.springGentle.spring; damping: Theme.springGentle.damping; epsilon: 0.005 }
        }
    ]

    fragmentShader: Qt.resolvedUrl("glass.frag.qsb")
}
