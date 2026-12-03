// Linha com nome (e descricao opcional) e interruptor. Sem nome, descricao nem icone vira so o interruptor (44 px), sem texto.
import QtQuick
import qs.config

Item {
    id: r
    property string label
    property string description
    property string icon
    property bool checked: false
    signal toggled(bool on)

    readonly property bool bare: label === "" && description === "" && icon === ""
    width: bare ? 44 : (parent ? parent.width : 300)
    height: bare ? 32 : Math.max(32, txt.implicitHeight)
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: true
    Keys.onReturnPressed: e => { r.toggled(!r.checked); e.accepted = true }
    Keys.onEnterPressed: e => { r.toggled(!r.checked); e.accepted = true }
    Keys.onSpacePressed: e => { r.toggled(!r.checked); e.accepted = true }

    UiIcon { id: ic; visible: r.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: r.icon; size: 17; color: Theme.muted; width: 22 }
    Column {
        id: txt
        visible: !r.bare
        x: ic.visible ? ic.width + 10 : 0
        width: Math.max(0, track.x - 14 - x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        UiText { width: parent.width; text: r.label; color: Theme.text; font.pixelSize: 13; wrapMode: Text.WordWrap }
        UiText { visible: r.description !== ""; width: parent.width; text: r.description; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.WordWrap }
    }
    Rectangle {
        id: track
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 44; height: 24; radius: 12
        // hover: um passo de tom (8 % do texto sobre o tom atual); pressionado: o botao estica
        color: r.checked ? (ma.containsMouse ? Qt.tint(Theme.accent, Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, 0.14)) : Theme.accent)
                         : (ma.containsMouse ? Qt.tint(Theme.cardHi, Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)) : Theme.cardHi)
        border.width: 1; border.color: r.checked ? Theme.accent : Theme.border
        Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 140 } }
        Rectangle {
            width: ma.pressed ? 22 : 18; height: 18; radius: 9
            y: 3; x: r.checked ? parent.width - width - 3 : 3
            color: r.checked ? Theme.accentText : Theme.muted
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }
        Rectangle { visible: r.activeFocus; anchors.fill: parent; anchors.margins: -3; radius: height / 2 + 3; color: "transparent"; border.width: 2; border.color: Theme.accent }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r.toggled(!r.checked) }
}
