// Campo de texto rebaixado; a borda so marca o foco.
import QtQuick
import QtQuick.Controls

TextField {
    id: f
    implicitHeight: 38
    color: Theme.text
    placeholderTextColor: Theme.muted
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.pixelSize: 13
    font.family: Theme.font
    leftPadding: 10
    rightPadding: 10
    selectByMouse: true
    background: Item {
        Frost { anchors.fill: parent; radius: 12; sheen: 0.4; liquidRadius: height / 2; liquidShadow: 10 }
        Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: f.activeFocus ? 1.5 : 0; border.color: Theme.accent }
    }
}
