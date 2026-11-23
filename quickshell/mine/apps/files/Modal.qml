// Dialogo dentro da janela: cartao solido centrado (ou perto de um ponto, sem escurecer: popover).
// Conteudo: filhos diretos; botoes em "buttons". Esc ou clique fora chamam dismissed().
import QtQuick
import QtQuick.Effects

Item {
    id: md
    anchors.fill: parent
    visible: false
    z: 60
    property string title
    property string subtitle
    property bool dim: true
    property point at: Qt.point(-1, -1)
    property int cardWidth: 440
    property real prog: 1
    default property alias content: body.data
    property alias buttons: btns.data
    signal dismissed
    function open(): void { visible = true; anim.restart(); card.forceActiveFocus() }
    function close(): void { visible = false }
    NumberAnimation { id: anim; target: md; property: "prog"; from: 0; to: 1; duration: Theme.dur(170); easing.type: Easing.OutCubic }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, md.dim ? 0.3 * md.prog : 0)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: md.dismissed(); onWheel: {} }
    }
    RectangularShadow { anchors.fill: card; radius: card.radius; blur: 30; offset.y: 8; color: Qt.rgba(0, 0, 0, 0.35); opacity: md.prog; scale: card.scale }
    Rectangle {
        id: card
        width: Math.min(md.cardWidth, md.width - 24)
        height: col.height + 40
        x: Math.round(md.at.x < 0 ? (md.width - width) / 2 : Math.max(8, Math.min(md.at.x - width / 2, md.width - width - 8)))   // inteiro: icones nitidos
        y: Math.round(md.at.y < 0 ? (md.height - height) / 2.3 : (md.at.y + height + 8 > md.height ? Math.max(8, md.at.y - height - 40) : md.at.y))
        radius: Theme.radius + 4
        color: Theme.card
        border.width: 1
        border.color: Theme.line
        opacity: md.prog
        scale: md.prog >= 1 ? 1 : 0.97 + 0.03 * md.prog
        Keys.onEscapePressed: md.dismissed()
        MouseArea { anchors.fill: parent }
        Column {
            id: col
            x: 20; y: 20
            width: parent.width - 40
            spacing: 14
            Txt { visible: text !== ""; width: parent.width; text: md.title; font.pixelSize: 16; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
            Txt { visible: text !== ""; width: parent.width; text: md.subtitle; color: Theme.muted; wrapMode: Text.Wrap; topPadding: -8 }
            Column { id: body; width: parent.width; spacing: 10 }
            Row { id: btns; anchors.right: parent.right; spacing: 8; visible: children.length > 0 }
        }
    }
}
