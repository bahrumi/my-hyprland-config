// Menu dentro da janela. Solido: o desfoque do Hyprland so pega o que esta atras da janela, nao as camadas dela.
// Itens: {text, icon, keys, act, on (marca), enabled, sep, danger, visible}. Abre do ponto clicado (escala 0,96 -> 1).
import QtQuick
import QtQuick.Effects

Item {
    id: pm
    anchors.fill: parent
    visible: false
    z: 50
    property var items: []
    property real px: 0
    property real py: 0
    property int hi: -1
    property real prog: 1
    readonly property bool up: py + card.height + 6 > height
    function show(list: var, x: real, y: real): void {
        items = list.filter(it => it && it.visible !== false)
        px = x; py = y; hi = -1
        visible = true
        anim.restart()
        card.forceActiveFocus()
    }
    function close(): void { visible = false }
    function pick(i: int): void {
        const it = items[i]
        if (!it || it.sep || it.enabled === false) return
        close()
        if (it.act) it.act()
    }
    function move(d: int): void {
        let i = hi
        for (let n = 0; n < items.length; n++) {
            i = (i + d + items.length) % items.length
            if (!items[i].sep && items[i].enabled !== false) { hi = i; return }
        }
    }
    NumberAnimation { id: anim; target: pm; property: "prog"; from: 0; to: 1; duration: Theme.dur(150); easing.type: Easing.OutCubic }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: pm.close(); onWheel: pm.close() }
    RectangularShadow { anchors.fill: card; radius: card.radius; blur: 22; offset.y: 6; color: Qt.rgba(0, 0, 0, 0.32); opacity: pm.prog; scale: card.scale; transformOrigin: card.transformOrigin }
    Rectangle {
        id: card
        width: 252
        height: col.height + 12
        x: Math.max(6, Math.min(pm.px, pm.width - width - 6))
        y: pm.up ? Math.max(6, pm.py - height) : pm.py
        radius: Theme.radius + 2
        color: Theme.card
        border.width: 1
        border.color: Theme.line
        opacity: pm.prog
        scale: 0.96 + 0.04 * pm.prog
        transformOrigin: pm.up ? Item.BottomLeft : Item.TopLeft
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Down) pm.move(1)
            else if (e.key === Qt.Key_Up) pm.move(-1)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) pm.pick(pm.hi)
            else if (e.key === Qt.Key_Escape) pm.close()
            e.accepted = true
        }
        Column {
            id: col
            x: 6; y: 6
            width: parent.width - 12
            Repeater {
                model: pm.items
                delegate: Item {
                    id: en
                    required property var modelData
                    required property int index
                    width: col.width
                    height: modelData.sep ? 9 : 32
                    readonly property bool off: modelData.enabled === false
                    Rectangle { visible: en.modelData.sep === true; anchors.centerIn: parent; width: parent.width - 12; height: 1; color: Theme.line }
                    Rectangle {
                        visible: !en.modelData.sep
                        anchors.fill: parent
                        radius: Theme.radius - 2
                        color: pm.hi === en.index && !en.off ? (en.modelData.danger ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16) : Theme.fillHi) : "transparent"
                        opacity: en.off ? 0.4 : 1
                        Glyph {
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            name: en.modelData.on === true ? "check" : (en.modelData.icon ?? "")
                            visible: en.modelData.on === true || (en.modelData.icon ?? "") !== ""
                            size: 16
                            color: en.modelData.danger ? Theme.danger : en.modelData.on === true ? Theme.accent : Theme.muted
                        }
                        Txt {
                            x: 34; width: parent.width - x - keysT.width - 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: en.modelData.text ?? ""
                            elide: Text.ElideRight
                            color: en.modelData.danger ? Theme.danger : Theme.text
                        }
                        Txt { id: keysT; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: en.modelData.keys ?? ""; color: Theme.muted; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; hoverEnabled: true; onContainsMouseChanged: if (containsMouse) pm.hi = en.index; onClicked: pm.pick(en.index) }
                    }
                }
            }
        }
    }
}
