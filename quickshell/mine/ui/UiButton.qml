// Botao: kind = "normal" | "accent" | "danger" | "ghost"; "checked" deixa em destaque (para seletores); icon = nome do Ico.
import QtQuick
import qs.config

Rectangle {
    id: b
    property string text
    property string icon
    property string kind: "normal"
    property bool checked: false
    property int pad: 14
    signal clicked

    readonly property bool iconOnly: text === "" && icon !== ""
    implicitWidth: iconOnly ? 34 : content.implicitWidth + pad * 2
    implicitHeight: 34
    radius: 10
    readonly property bool hot: checked || kind === "accent"
    // destaque: no hover, 14 % do tom do texto sobre o acento (claro e escuro); foco por teclado = aro de acento
    color: hot ? (mouse.containsMouse ? Qt.tint(Theme.accent, Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, 0.14)) : Theme.accent)
        : kind === "danger" ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, mouse.containsMouse ? 0.22 : 0.12)
        : kind === "ghost" ? (mouse.containsMouse ? Theme.cardHi : "transparent")
        : (mouse.containsMouse ? Theme.fillHi : Theme.fill)
    border.width: 0   // tom em vez de contorno
    border.color: hot ? Theme.accent : (kind === "danger" ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.5) : Theme.border)
    opacity: mouse.pressed ? 0.8 : (enabled ? 1 : 0.45)
    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { enabled: b.visible; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 120 } }
    activeFocusOnTab: true
    Keys.onReturnPressed: e => { if (enabled) { b.clicked(); e.accepted = true } }
    Keys.onEnterPressed: e => { if (enabled) { b.clicked(); e.accepted = true } }
    Keys.onSpacePressed: e => { if (enabled) { b.clicked(); e.accepted = true } }
    Rectangle { visible: b.activeFocus; anchors.fill: parent; anchors.margins: -3; radius: b.radius + 3; color: "transparent"; border.width: 2; border.color: Theme.accent }

    readonly property color fg: hot ? Theme.accentText : (kind === "danger" ? Theme.danger : Theme.text)
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        UiIcon { visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: b.icon; size: 16; color: b.fg }
        UiText {
            visible: b.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: b.text
            font.pixelSize: 13
            font.weight: Font.Medium
            color: b.fg
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
