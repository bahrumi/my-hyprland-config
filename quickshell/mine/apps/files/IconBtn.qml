// Botao so de icone (barra de ferramentas, lateral). "on" marca o estado ligado com o destaque.
import QtQuick

Rectangle {
    id: b
    property string icon
    property string tip
    property bool on: false
    property int size: 18
    property color tone: Theme.text
    property bool chip: false
    readonly property bool hovered: ma.containsMouse
    signal clicked
    implicitWidth: 36
    implicitHeight: 36
    radius: 11
    color: "transparent"
    Frost { anchors.fill: parent; visible: b.on || b.chip; radius: b.radius; sheen: 0.5; upper: b.on ? Theme.pillTop : Theme.paneTop; lower: b.on ? Theme.pillBot : Theme.paneBot
        liquidRadius: Math.min(b.radius, height / 2); lens: b.chip && !b.on; prominent: b.on }
    Rectangle { anchors.fill: parent; radius: b.radius; color: ma.pressed ? Theme.fillHi : Theme.hover; visible: (ma.containsMouse || ma.pressed) && !b.on }
    opacity: enabled ? 1 : 0.38
    Behavior on color { enabled: b.visible; ColorAnimation { duration: 110 } }
    scale: ma.pressed ? 0.93 : 1
    Behavior on scale { enabled: b.visible; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Glyph { anchors.centerIn: parent; name: b.icon; size: b.size; color: b.on ? Theme.accent : b.tone }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onPressed: Tips.show(b, "")   // a dica nao fica por cima do menu que o botao abre
        onClicked: b.clicked()
        onContainsMouseChanged: Tips.show(b, containsMouse ? b.tip : "")
    }
}
