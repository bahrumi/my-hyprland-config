// Janela nao modal. Os alvos pertencem ao pedido que a abriu.
import QtQuick

Window {
    id: dialog
    required property var targets
    property var colors: ({})
    title: "Propriedades — " + (targets.length === 1 ? targets[0].name : Helper.plural(targets.length, "item", "itens"))
    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowCloseButtonHint
    modality: Qt.NonModal
    width: 410
    height: Math.min(580, Screen.desktopAvailableHeight)
    minimumWidth: 290
    minimumHeight: 240
    color: Theme.bg
    onClosing: dialog.destroy()
    Shortcut { sequences: ["Escape", "Ctrl+W"]; onActivated: dialog.close() }
    Props {
        anchors { fill: parent; margins: 10; bottomMargin: 52 }
        rows: dialog.targets
        colors: dialog.colors
    }
    Btn {
        anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 9 }
        text: "Fechar"
        activeFocusOnTab: true
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        onClicked: dialog.close()
    }
}
