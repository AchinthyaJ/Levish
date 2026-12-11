import QtQuick
import "." as Pal

Item {
    id: root

    property bool open: false
    property real collapsedScaleX: 0.25
    property real collapsedScaleY: 0.14
    property bool fromBottom: false
    property bool motionOn: !(Pal.Palette.store && Pal.Palette.store.reducedMotion)
    property bool warpOn: motionOn && (!Pal.Palette.store || Pal.Palette.store.liquidWarp !== false)

    property real scaleX: open ? 1.0 : collapsedScaleX
    property real scaleY: open ? 1.0 : collapsedScaleY
    property real offsetY: open ? 0.0 : (fromBottom ? 14.0 : -14.0)
    property real bodyOpacity: open ? 1.0 : 0.0
    property real contentOpacity: open ? 1.0 : 0.0
    property real contentOffsetY: open ? 0.0 : (fromBottom ? 12.0 : -12.0)
    property real contentScale: open ? 1.0 : 0.94
    property real crestGlow: 0.0
    property real wave: 0.0
    property real warp: 0.0

    readonly property bool warpActive: root.warpOn && Math.abs(root.warp) > 0.01

    state: root.open ? "open" : "closed"

    states: [
        State {
            name: "closed"
            PropertyChanges {
                target: root
                scaleX: root.collapsedScaleX
                scaleY: root.collapsedScaleY
                offsetY: root.fromBottom ? 14.0 : -14.0
                bodyOpacity: 0.0
                contentOpacity: 0.0
                contentOffsetY: root.fromBottom ? 12.0 : -12.0
                contentScale: 0.94
                crestGlow: 0.0
                wave: 0.0
                warp: 0.0
            }
        },
        State {
            name: "open"
            PropertyChanges {
                target: root
                scaleX: 1.0
                scaleY: 1.0
                offsetY: 0.0
                bodyOpacity: 1.0
                contentOpacity: 1.0
                contentOffsetY: 0.0
                contentScale: 1.0
                crestGlow: 0.0
                wave: 0.0
                warp: 0.0
            }
        }
    ]

    transitions: [
        Transition {
            from: "closed"
            to: "open"
            enabled: root.motionOn

            ParallelAnimation {
                NumberAnimation {
                    target: root
                    property: "bodyOpacity"
                    to: 1.0
                    duration: 85
                    easing.type: Easing.OutCubic
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "scaleX"
                        to: 1.032
                        duration: 210
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "scaleX"
                        to: 1.0
                        duration: 240
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.25
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "scaleY"
                        to: 1.055
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "scaleY"
                        to: 1.0
                        duration: 260
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.35
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "offsetY"
                        to: root.fromBottom ? -4.0 : 4.0
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "offsetY"
                        to: 0.0
                        duration: 240
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    PauseAnimation { duration: 65 }
                    ParallelAnimation {
                        NumberAnimation {
                            target: root
                            property: "contentOpacity"
                            to: 1.0
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: root
                            property: "contentOffsetY"
                            to: 0.0
                            duration: 260
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: root
                            property: "contentScale"
                            to: 1.0
                            duration: 260
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.1
                        }
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "crestGlow"
                        to: 1.0
                        duration: 95
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "crestGlow"
                        to: 0.0
                        duration: 340
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "wave"
                        from: 0.0
                        to: root.warpOn ? 1.15 : 0.0
                        duration: root.warpOn ? 380 : 0
                        easing.type: Easing.OutCubic
                    }
                    PropertyAction {
                        target: root
                        property: "wave"
                        value: 0.0
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "warp"
                        from: 0.0
                        to: root.warpOn ? 1.0 : 0.0
                        duration: root.warpOn ? 65 : 0
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "warp"
                        to: 0.0
                        duration: root.warpOn ? 300 : 0
                        easing.type: Easing.OutCubic
                    }
                }
            }
        },
        Transition {
            from: "open"
            to: "closed"
            enabled: root.motionOn

            ParallelAnimation {
                ParallelAnimation {
                    NumberAnimation {
                        target: root
                        property: "contentOpacity"
                        to: 0.0
                        duration: 105
                        easing.type: Easing.InCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "contentOffsetY"
                        to: root.fromBottom ? 10.0 : -10.0
                        duration: 120
                        easing.type: Easing.InCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "contentScale"
                        to: 0.92
                        duration: 120
                        easing.type: Easing.InCubic
                    }
                }

                NumberAnimation {
                    target: root
                    property: "scaleX"
                    to: root.collapsedScaleX
                    duration: 245
                    easing.type: Easing.InBack
                    easing.overshoot: 0.9
                }

                NumberAnimation {
                    target: root
                    property: "scaleY"
                    to: root.collapsedScaleY
                    duration: 245
                    easing.type: Easing.InBack
                    easing.overshoot: 1.0
                }

                NumberAnimation {
                    target: root
                    property: "offsetY"
                    to: root.fromBottom ? 14.0 : -14.0
                    duration: 245
                    easing.type: Easing.InCubic
                }

                SequentialAnimation {
                    PauseAnimation { duration: 105 }
                    NumberAnimation {
                        target: root
                        property: "bodyOpacity"
                        to: 0.0
                        duration: 135
                        easing.type: Easing.InQuad
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "crestGlow"
                        to: 0.65
                        duration: 70
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "crestGlow"
                        to: 0.0
                        duration: 170
                        easing.type: Easing.InCubic
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "wave"
                        from: root.warpOn ? 0.88 : 0.0
                        to: 0.0
                        duration: root.warpOn ? 220 : 0
                        easing.type: Easing.InCubic
                    }
                }

                SequentialAnimation {
                    NumberAnimation {
                        target: root
                        property: "warp"
                        from: 0.0
                        to: root.warpOn ? -0.85 : 0.0
                        duration: root.warpOn ? 60 : 0
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "warp"
                        to: 0.0
                        duration: root.warpOn ? 160 : 0
                        easing.type: Easing.InQuad
                    }
                }
            }
        }
    ]
}
