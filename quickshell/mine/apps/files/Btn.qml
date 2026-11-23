// Botao com texto: kind = normal | accent | danger | ghost.
import QtQuick

Rectangle {
    id: b
    property string text
    property string icon
    property string kind: "normal"
    signal clicked
    implicitWidth: row.implicitWidth + 28
    implicitHeight: 34
    radius: Theme.radius
    color: kind === "accent" ? (ma.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
        : kind === "danger" ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, ma.containsMouse ? 0.26 : 0.16)
        : kind === "ghost" ? (ma.containsMouse ? Theme.fill : "transparent")
        : (ma.containsMouse ? Theme.fillHi : Theme.fill)
    opacity: enabled ? 1 : 0.4
    scale: ma.pressed ? 0.97 : 1
    Behavior on scale { enabled: b.visible; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    readonly property color fg: kind === "accent" ? Theme.accentText : kind === "danger" ? Theme.danger : Theme.text
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Glyph { visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: b.icon; size: 16; color: b.fg }
        Txt { anchors.verticalCenter: parent.verticalCenter; text: b.text; font.weight: Font.Medium; color: b.fg }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
}
