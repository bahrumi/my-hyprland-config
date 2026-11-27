// Menu dentro da janela. Solido: o desfoque do Hyprland so pega o que esta atras da janela, nao as camadas dela.
// Itens: {text, icon, keys, act, on (marca), enabled, sep, danger, visible}. Abre do ponto clicado (escala 0,96 -> 1).
// Fileira de cores de pasta: {swatches: true, current, pick(nome), custom()} (6 prontas, matiz livre e "sem cor").
import QtQuick
import QtQuick.Effects
import QtQuick.Controls as Controls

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
        scroll.contentY = 0
        visible = true
        anim.restart()
        card.forceActiveFocus()
    }
    function close(): void { visible = false }
    function pick(i: int): void {
        const it = items[i]
        if (!it || it.sep || it.swatches || it.enabled === false) return
        close()
        if (it.act) it.act()
    }
    function move(d: int): void {
        let i = hi
        for (let n = 0; n < items.length; n++) {
            i = (i + d + items.length) % items.length
            if (items[i].sep || items[i].swatches || items[i].enabled === false) continue
            hi = i
            const row = entries.itemAt(i)
            if (row && row.y < scroll.contentY) scroll.contentY = row.y
            else if (row && row.y + row.height > scroll.contentY + scroll.height) scroll.contentY = row.y + row.height - scroll.height
            return
        }
    }
    NumberAnimation { id: anim; target: pm; property: "prog"; from: 0; to: 1; duration: Theme.dur(150); easing.type: Easing.OutCubic }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: pm.close(); onWheel: pm.close() }
    RectangularShadow { anchors.fill: card; radius: card.radius; blur: 22; offset.y: 6; color: Qt.rgba(0, 0, 0, 0.32); opacity: pm.prog; scale: card.scale; transformOrigin: card.transformOrigin }
    Rectangle {
        id: card
        width: 252
        height: Math.min(col.height + 12, pm.height - 12)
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
        Flickable {
            id: scroll
            anchors { fill: parent; margins: 6 }
            contentHeight: col.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Controls.ScrollBar.vertical: Controls.ScrollBar {}
            Column {
                id: col
                width: scroll.width
                Repeater {
                    id: entries
                    model: pm.items
                    delegate: Item {
                        id: en
                        required property var modelData
                        required property int index
                        width: col.width
                        height: modelData.sep ? 9 : modelData.swatches ? 40 : 32
                        readonly property bool off: modelData.enabled === false
                        Rectangle { visible: en.modelData.sep === true; anchors.centerIn: parent; width: parent.width - 12; height: 1; color: Theme.line }
                        Row {
                            visible: en.modelData.swatches === true
                            anchors.verticalCenter: parent.verticalCenter
                            x: 10
                            spacing: 8
                            Repeater {
                                model: en.modelData.swatches ? Art.colorNames.concat(["custom", ""]) : []
                                delegate: Rectangle {
                                    id: dot
                                    required property string modelData
                                    readonly property string cur: en.modelData.current ?? ""
                                    readonly property bool on: modelData === "custom" ? cur.startsWith("h:") : cur === modelData
                                    width: 22; height: 22; radius: 11
                                    color: modelData === "" ? "transparent" : modelData === "custom" ? "transparent" : Art.tintOf(modelData)
                                    border.width: modelData === "" ? 1.5 : 0
                                    border.color: Theme.muted
                                    scale: dm.containsMouse ? 1.15 : 1
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                    // matiz livre: o trilho de cores do tema dentro da bolinha
                                    Rectangle {
                                        visible: dot.modelData === "custom"
                                        anchors.fill: parent
                                        radius: 11
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: Art.tintOf("h:0") }
                                            GradientStop { position: 0.25; color: Art.tintOf("h:90") }
                                            GradientStop { position: 0.5; color: Art.tintOf("h:180") }
                                            GradientStop { position: 0.75; color: Art.tintOf("h:270") }
                                            GradientStop { position: 1; color: Art.tintOf("h:350") }
                                        }
                                    }
                                    // sem cor: circulo vazado com um risco
                                    Rectangle { visible: dot.modelData === ""; anchors.centerIn: parent; width: 1.5; height: 16; rotation: 45; color: Theme.muted }
                                    // escolhida: anel por fora
                                    Rectangle { visible: dot.on; anchors.centerIn: parent; width: 30; height: 30; radius: 15; color: "transparent"; border.width: 2; border.color: Theme.text }
                                    MouseArea {
                                        id: dm
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onContainsMouseChanged: Tips.show(dot, containsMouse ? (dot.modelData === "custom" ? "Escolher cor…" : dot.modelData === "" ? "Sem cor (a do tema)" : Art.colorLabels[dot.modelData]) : "")
                                        onClicked: {
                                            Tips.show(dot, "")
                                            const it = en.modelData
                                            pm.close()
                                            if (dot.modelData === "custom") it.custom(); else it.pick(dot.modelData)
                                        }
                                    }
                                }
                            }
                        }
                        Rectangle {
                            visible: !en.modelData.sep && !en.modelData.swatches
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
}
