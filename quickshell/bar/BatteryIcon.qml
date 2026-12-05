// Modern pill battery: crisp capsule border, full-bleed rounded charge fill,
// terminal nub, and centered charging bolt.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Item {
    id: batt
    property real level: 0          // 0..100
    property bool charging: false
    readonly property bool low: !charging && level <= 20
    readonly property color stateColor: charging ? Pal.Palette.ok : (low ? Pal.Palette.danger : Pal.Palette.text)

    implicitWidth: 28
    implicitHeight: 18

    Rectangle {
        id: body
        width: 24; height: 13
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        radius: 4.5
        color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.10)
        border.width: 1.3
        border.color: (batt.charging || batt.low) ? batt.stateColor : Qt.rgba(Pal.Palette.text.r, Pal.Palette.text.g, Pal.Palette.text.b, 0.72)
        Behavior on border.color { ColorAnimation { duration: Theme.dur(200) } }

        // Bold rounded inner fill
        Rectangle {
            x: 2; y: 2
            height: body.height - 4
            width: Math.max(height, (body.width - 4) * Math.max(0, Math.min(100, batt.level)) / 100)
            visible: batt.level > 0
            radius: 2.5
            color: batt.stateColor
            Behavior on width { NumberAnimation { duration: Theme.dur(350); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
        }

        C.Icon {
            anchors.centerIn: parent
            width: 11; height: 11
            kind: "bolt"
            tint: batt.level > 55 ? "#0f172a" : "#ffffff"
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
