// Modern pill battery with 10 discrete charge states (1 per 10% step, plus 0% empty),
// proportional fill down to a narrow low-battery sliver, warning/danger states, and charging bolt.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Item {
    id: batt
    property real level: 0          // 0..100
    property bool charging: false

    readonly property int clampedLevel: Math.max(0, Math.min(100, Math.round(level)))
    // 10 distinct non-empty tiers: 1 (1-10%), 2 (11-20%), ..., 10 (91-100%), and 0 for 0%.
    readonly property int tier: clampedLevel <= 0 ? 0 : Math.min(10, Math.ceil(clampedLevel / 10))
    readonly property bool low: !charging && tier <= 2
    readonly property bool warn: !charging && tier === 3
    readonly property color stateColor: charging ? Pal.Palette.ok
                                    : (low ? Pal.Palette.danger
                                    : (warn ? Pal.Palette.warning : Pal.Palette.text))

    implicitWidth: 30
    implicitHeight: 18

    Rectangle {
        id: body
        width: 26; height: 13
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        radius: 4.5
        color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.10)
        border.width: 1.3
        border.color: (batt.charging || batt.low || batt.warn)
                      ? batt.stateColor
                      : Qt.rgba(Pal.Palette.text.r, Pal.Palette.text.g, Pal.Palette.text.b, 0.72)
        Behavior on border.color { ColorAnimation { duration: Theme.dur(200) } }

        // 10-step charge fill: 10% fills 1/10th of the inner track instead of clamping to a thick block.
        Rectangle {
            id: fillBar
            x: 2; y: 2
            height: body.height - 4
            width: batt.tier <= 0 ? 0 : Math.max(2, (body.width - 4) * (batt.tier / 10))
            visible: batt.tier > 0
            radius: Math.min(2.3, width / 2)
            color: batt.stateColor
            Behavior on width { NumberAnimation { duration: Theme.dur(350); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
        }

        C.Icon {
            anchors.centerIn: parent
            width: 11; height: 11
            kind: "bolt"
            tint: batt.tier >= 6 ? "#0f172a" : "#ffffff"
            visible: batt.charging
        }
    }

    // Rounded terminal nub on the right edge.
    Rectangle {
        x: body.x + body.width + 1.5
        width: 2; height: 5.5; radius: 1
        anchors.verticalCenter: parent.verticalCenter
        color: body.border.color
        Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
    }
}
