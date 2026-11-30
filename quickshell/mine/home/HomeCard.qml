// Cartao do painel Inicio: fundo, borda e um titulo opcional com icone; os filhos ficam em "body" (abaixo do titulo).
import QtQuick
import qs.config
import qs.ui

Rectangle {
    id: c
    property string title
    property string icon
    property int pad: 14
    default property alias content: body.data
    property alias body: body
    property alias headerRight: hr.data

    radius: 14
    color: Settings.glass ? "transparent" : Theme.glc(Theme.card, 1.15)
    border.width: 0   // o tom separa (sem contorno)
    border.color: Theme.border
    // no vidro, o cartao e um vidro fosco: o mesmo tom, mais claro em cima, com a borda de luz e o reflexo
    Frost { anchors.fill: parent; visible: Settings.glass; radius: c.radius; upper: Theme.wash(Theme.glc(Theme.card, 1.15), 0.08); lower: Theme.glc(Theme.card, 1.15) }

    Item {
        id: head
        z: 1
        visible: c.title !== ""
        x: c.pad; y: c.pad - 2
        height: visible ? 24 : 0
        width: Math.max(0, hr.x - x - 8)
        Rectangle {
            id: badge
            visible: c.icon !== ""
            width: 24; height: 24; radius: 8
            color: Theme.primaryContainer
            UiIcon { anchors.centerIn: parent; name: c.icon; size: 15; color: Theme.primaryContainerInk }
        }
        UiText { x: badge.visible ? badge.width + 8 : 0; width: Math.max(0, head.width - x); elide: Text.ElideRight; text: c.title; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
    }
    Row { id: hr; anchors { right: parent.right; rightMargin: c.pad - 4; verticalCenter: head.verticalCenter } spacing: 6 }
    Item {
        id: body
        z: 1
        x: c.pad
        y: head.visible ? head.y + head.height + 10 : c.pad
        width: c.width - c.pad * 2
        height: c.height - y - c.pad
    }
}
