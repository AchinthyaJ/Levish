// The live colour palette. Every colour a component draws from the palette is a property here, so
// a change in Settings reaches the whole shell at once. Values come from the configuration through
// ThemeStore; Theme.js supplies the defaults when there is no store (for example in unit tests).
//
// Overlays (borders, hover tints, separators) are the palette's ink colour at a fixed opacity, so
// a light palette gets dark overlays and a dark palette gets light ones.
pragma Singleton
import QtQuick
import "Theme.js" as Theme

QtObject {
    id: palette

    // Set once by ThemeStore when it loads.
    property var store: null

    // ── Base colours (opaque, from the configuration) ───────────────────────
    readonly property color window: store ? store.paletteWindow : Theme.windowBg
    readonly property color sidebar: store ? store.paletteSidebar : Theme.sidebarBg
    readonly property color text: store ? store.paletteText : Theme.text
    readonly property color textPrimary: text
    readonly property color textSecondary: liquidGlass
        ? Qt.rgba(ink.r, ink.g, ink.b, 0.84)
        : (store ? store.paletteTextSecondary : Theme.textSecondary)
    readonly property color muted: liquidGlass
        ? Qt.rgba(ink.r, ink.g, ink.b, 0.64)
        : (store ? store.paletteMuted : Theme.muted)
    readonly property string fontFamily: store ? store.fontFamily : Theme.fontFamily
    readonly property color ink: store ? store.paletteInk : "#ffffff"
    readonly property color iconTile: store ? store.paletteIconTile : Theme.iconTile
    readonly property color ok: store ? store.paletteOk : Theme.ok
    readonly property color warning: store ? store.paletteWarning : Theme.warning
    readonly property color danger: store ? store.paletteDanger : Theme.danger
    // Solid cards (the performance tiles and similar panels). In Liquid Glass mode, cards use a
    // light translucent tint and subtle hairline border so they don't stack opacity over the blur.
    readonly property color cardBase: store ? store.paletteCard : Theme.solidCard
    readonly property color cardEdgeBase: store ? store.paletteCardEdge : Theme.solidCardEdge
    readonly property color card: liquidGlass ? Qt.rgba(cardBase.r, cardBase.g, cardBase.b, 0.07) : cardBase
    readonly property color cardEdge: liquidGlass ? Qt.rgba(ink.r, ink.g, ink.b, 0.10) : cardEdgeBase
    readonly property color accent: store ? store.accentColor : Theme.accent

    // ── Glass surfaces: base colour plus the configured opacity ──────────────
    readonly property bool liquidGlass: store ? store.surfaceStyle === "liquid" : false
    readonly property color barBaseRgb: store ? store.barBase : Theme.glass
    readonly property color glass: store ? store.glassColor : Theme.glass
    // Morph bridge colour shared by the bar's bottom seam and the top edge of drop-down panels:
    // matches `glass` 1:1 so the bar and panel meet seamlessly at the exact same colour.
    readonly property color glassMorph: glass
    readonly property color dockGlass: store ? store.dockGlass : Theme.dockGlass
    readonly property color dockTip: Qt.rgba(dockBaseRgb.r, dockBaseRgb.g, dockBaseRgb.b, liquidGlass ? 0.35 : 0.9)
    readonly property color dockBaseRgb: store ? store.dockBase : Theme.dockGlass

    // ── Overlays: ink at the opacities the design uses ───────────────────────
    readonly property color surface: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.03 : 0.07)
    readonly property color surfaceHover: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.07 : 0.08)
    readonly property color surfaceEdge: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.10 : 0.09)
    readonly property color controlFill: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.04 : 0.08)
    readonly property color controlEdge: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.11 : 0.13)
    readonly property color track: Qt.rgba(ink.r, ink.g, ink.b, 0.13)
    readonly property color glassEdge: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.14 : 0.2)
    readonly property color dockEdge: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.14 : 0.17)
    readonly property color dockHover: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.10 : 0.13)
    readonly property color dockActive: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.07 : 0.08)
    readonly property color dockRule: Qt.rgba(ink.r, ink.g, ink.b, liquidGlass ? 0.14 : 0.15)
    readonly property color dockDot: Qt.rgba(ink.r, ink.g, ink.b, 0.91)
}

