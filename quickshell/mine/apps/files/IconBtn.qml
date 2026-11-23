// Botao so de icone (barra de ferramentas, lateral). "on" marca o estado ligado com o destaque.
import QtQuick

Rectangle {
    id: b
    property string icon
    property string tip
    property bool on: false
    property int size: 18
    property color tone: Theme.text
    readonly property bool hovered: ma.containsMouse
    signal clicked
    implicitWidth: 34
    implicitHeight: 34
    radius: Theme.radius - 1
    color: on ? Theme.tint(0.2) : (ma.containsMouse ? Theme.fillHi : "transparent")
    opacity: enabled ? 1 : 0.38
    Behavior on color { enabled: b.visible; ColorAnimation { duration: 110 } }
    scale: ma.pressed ? 0.93 : 1
    Behavior on scale { enabled: b.visible; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Glyph { anchors.centerIn: parent; name: b.icon; size: b.size; color: b.on ? Theme.accent : b.tone }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: b.clicked()
        onContainsMouseChanged: Tips.show(b, containsMouse ? b.tip : "")
    }
}
