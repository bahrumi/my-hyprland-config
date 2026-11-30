// Caixa de marcar com rotulo.
import QtQuick

Row {
    id: ck
    property bool checked: false
    property string text
    spacing: 9
    Rectangle {
        width: 18; height: 18; radius: 5
        anchors.verticalCenter: parent.verticalCenter
        color: ck.checked ? Theme.accent : "transparent"
        border.width: ck.activeFocus ? 2 : ck.checked ? 0 : 1.5
        border.color: ck.activeFocus ? Theme.accent : Theme.muted
        Glyph { anchors.centerIn: parent; visible: ck.checked; name: "check"; size: 14; color: Theme.accentText }
    }
    Txt { anchors.verticalCenter: parent.verticalCenter; text: ck.text }
    TapHandler { onTapped: ck.checked = !ck.checked }
}
