// Media playback card: album art, title/artist, prev/play/next controls.
// Standalone reusable component; ControlCenter also has this logic inline.
// Hidden when no player is active (store.media.player === "").
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

GlassCard {
    id: card
    property var media: ({ player: "", playing: false, title: "", artist: "", art_url: "" })

    // Command pipe — caller sets this or uses _cmd() directly
    signal action(string name)

    visible: card.media.player !== ""
    tint: 0.32
    implicitHeight: 80

    RowLayout {
        anchors { fill: parent; margins: 12 }
        spacing: 12

        // Album art (or note icon fallback)
        Rectangle {
            Layout.preferredWidth: 52; Layout.preferredHeight: 52
            radius: 12; color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.122); clip: true
            Image {
                id: art; anchors.fill: parent
                source: card.media.art_url || ""
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
            }
            C.Icon {
                anchors.centerIn: parent
                width: 20; height: 20
                kind: "note"; tint: Pal.Palette.accent
                visible: !art.visible
            }
        }

        ColumnLayout {
            Layout.fillWidth: true; spacing: 2
            Text {
                text: card.media.title || ""
                color: Pal.Palette.text; font.pixelSize: Theme.fs(13); font.weight: Font.Medium
                elide: Text.ElideRight; Layout.fillWidth: true
            }
            Text {
                text: card.media.artist || ""
                color: Pal.Palette.muted; font.pixelSize: Theme.fs(10)
                elide: Text.ElideRight; Layout.fillWidth: true
            }
        }

        // Transport controls (GlassButtonGroup)
        GlassButtonGroup {
            size: "md"
            items: [
                { kind: "prev", act: "previous", label: "Previous", primary: false },
                { kind: card.media.playing ? "pause" : "play", act: "play_pause", label: card.media.playing ? "Pause" : "Play", primary: true },
                { kind: "next", act: "next", label: "Next", primary: false }
            ]
            onTriggered: (act) => card.action(act)
        }
    }
}
