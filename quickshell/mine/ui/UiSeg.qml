// Seletor segmentado: options = [[valor, rotulo, icone?], ...]; a opcao escolhida ganha uma pilula que desliza.
// fill: true estica para a largura do pai (cada opcao com a mesma largura).
import QtQuick
import qs.config

Rectangle {
    id: s
    property var options: []
    property var value
    property bool fill: false
    signal picked(var v)

    readonly property int cur: options.findIndex(o => o[0] === value)
    width: fill && parent ? parent.width : row.implicitWidth + 8
    height: 36
    radius: 10
    color: Settings.glass ? "transparent" : Theme.fill
    border.width: 0
    opacity: enabled ? 1 : 0.45
    // teclado: Tab foca (aro de acento) e as setas trocam a opcao
    activeFocusOnTab: true
    Keys.onLeftPressed: e => { if (options.length && cur !== 0) s.picked(options[cur < 0 ? options.length - 1 : cur - 1][0]); e.accepted = true }
    Keys.onRightPressed: e => { if (cur < options.length - 1) s.picked(options[cur + 1][0]); e.accepted = true }
    Rectangle { visible: s.activeFocus; anchors.fill: parent; anchors.margins: -3; radius: s.radius + 3; color: "transparent"; border.width: 2; border.color: Theme.accent }
    Frost { anchors.fill: parent; visible: Settings.glass; radius: s.radius; sheen: 0.4; upper: Theme.frostCapTop; lower: Theme.frostCapBot }

    Rectangle {
        id: pill
        readonly property Item it: (rep.count, s.cur >= 0 ? rep.itemAt(s.cur) : null)
        visible: !!it
        x: it ? row.x + it.x : 4
        width: it ? it.width : 0
        y: 4; height: parent.height - 8; radius: 7
        color: Settings.glass ? "transparent" : Theme.accent
        Frost { anchors.fill: parent; visible: Settings.glass; radius: 7; sheen: 0.6; upper: Theme.frostPillTop; lower: Theme.frostPillBot }
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    Row {
        id: row
        x: 4; y: 4
        height: parent.height - 8
        Repeater {
            id: rep
            model: s.options
            delegate: Item {
                id: opt
                required property var modelData
                required property int index
                readonly property bool on: index === s.cur
                width: s.fill ? (s.width - 8) / Math.max(1, s.options.length) : content.implicitWidth + 26
                height: row.height
                Rectangle { anchors.fill: parent; radius: 7; color: Theme.cardHi; opacity: opt.on ? 0 : (ma.pressed ? 1 : (ma.containsMouse ? 0.7 : 0)); Behavior on opacity { NumberAnimation { duration: 120 } } }
                Row {
                    id: content
                    anchors.centerIn: parent
                    spacing: 6
                    UiIcon {
                        visible: !!opt.modelData[2]
                        anchors.verticalCenter: parent.verticalCenter
                        name: opt.modelData[2] ?? ""
                        size: 16
                        color: opt.on ? (Settings.glass ? Theme.accent : Theme.accentText) : (ma.containsMouse ? Theme.text : Theme.muted)
                    }
                    UiText {
                        visible: String(opt.modelData[1]) !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: opt.modelData[1]
                        font.pixelSize: 13
                        font.weight: opt.on ? Font.DemiBold : Font.Medium
                        color: opt.on ? (Settings.glass ? Theme.accent : Theme.accentText) : (ma.containsMouse ? Theme.text : Theme.muted)
                    }
                }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.picked(opt.modelData[0]) }
            }
        }
    }
}
