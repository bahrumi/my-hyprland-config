// Janela nao modal. Os alvos pertencem ao pedido que a abriu.
import QtQuick

Window {
    id: dialog
    required property var targets
    property var colors: ({})
    readonly property alias details: pane
    readonly property var picker: appPage.item
    title: "Propriedades — " + (targets.length === 1 ? targets[0].name : Helper.plural(targets.length, "item", "itens"))
    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowCloseButtonHint
    modality: Qt.NonModal
    width: Math.min(470, Screen.desktopAvailableWidth)
    height: Math.min(588, Screen.desktopAvailableHeight)
    minimumWidth: 300
    minimumHeight: 292
    color: "transparent"
    onClosing: dialog.destroy()
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (!appPage.active) dialog.close()
            else if (!dialog.picker?.writeId) appPage.active = false
        }
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: dialog.close() }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.winTop }
            GradientStop { position: 1; color: Theme.winBot }
        }
    }
    Props {
        id: pane
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: footer.top }
        visible: !appPage.active
        rows: dialog.targets
        colors: dialog.colors
        onChooseApp: appPage.active = true
    }
    Item {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 48; visible: !appPage.active
        Btn {
            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
            text: "Fechar"; activeFocusOnTab: true
            Keys.onReturnPressed: clicked(); Keys.onSpacePressed: clicked()
            border.width: activeFocus ? 1 : 0; border.color: Theme.accent
            onClicked: dialog.close()
        }
    }
    Loader {
        id: appPage
        active: false
        anchors { fill: parent; margins: 16 }
        sourceComponent: AppPicker {
            path: dialog.targets[0].path
            forDefault: true
            onDismissed: appPage.active = false
            onFinished: appPage.active = false
        }
        onActiveChanged: if (!active) Qt.callLater(pane.focusAppAction)
    }
}
