// Campo de texto rebaixado; a borda so marca o foco.
import QtQuick
import QtQuick.Controls

TextField {
    id: f
    implicitHeight: 34
    color: Theme.text
    placeholderTextColor: Theme.muted
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.pixelSize: 13
    font.family: Theme.font
    leftPadding: 10
    rightPadding: 10
    selectByMouse: true
    background: Rectangle {
        radius: Theme.radius
        color: Theme.track
        border.width: f.activeFocus ? 1.5 : 0
        border.color: Theme.accent
    }
}
