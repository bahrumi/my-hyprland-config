// Campo de texto estilizado.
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
    selectByMouse: true
    background: Rectangle {
        radius: 10
        color: Theme.track
        border.width: f.activeFocus ? 1.5 : 0   // campo rebaixado (escuro); a borda so marca o foco
        border.color: Theme.accent
    }
}
