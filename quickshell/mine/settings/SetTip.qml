// SetTip: dica de texto ao passar o mouse num botao so de icone. Ponha dentro do botao:
//   UiButton { icon: "trash"; kind: "ghost"; SetTip { text: "Apagar o módulo" } }
// Atraso so na primeira dica; uma que abre em ate 600 ms depois da anterior aparece na hora. O cartao mora na raiz da janela
// (nao e cortado pela pagina) e nao existe parado: so aparece com o mouse em cima.
import QtQuick
import qs.config
import qs.ui

Item {
    id: tip
    property string text: ""
    property bool shown: false
    anchors.fill: parent

    function hide() {
        tipT.stop()
        if (shown) { shown = false; SetK.tipHideAt = Date.now() }
    }
    HoverHandler {
        onHoveredChanged: {
            if (hovered && tip.text !== "") {
                if (Date.now() - SetK.tipHideAt < 600) tip.shown = true
                else tipT.restart()
            } else tip.hide()
        }
    }
    Timer { id: tipT; interval: 450; onTriggered: tip.shown = tip.text !== "" }
    Component.onDestruction: if (shown) SetK.tipHideAt = Date.now()

    Rectangle {
        id: card
        parent: tip.Window.contentItem
        z: 1000
        visible: opacity > 0.01
        opacity: tip.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: SetK.fast; easing.type: Easing.OutCubic } }
        readonly property point at: { tip.shown; tip.width; tip.height; return parent ? tip.mapToItem(parent, 0, 0) : Qt.point(0, 0) }
        readonly property real below: at.y + tip.height + 6
        width: tipTx.implicitWidth + 20; height: 28; radius: 8
        x: parent ? Math.max(8, Math.min(parent.width - width - 8, at.x + tip.width / 2 - width / 2)) : 0
        y: parent && below + height > parent.height - 8 ? at.y - height - 6 : below
        color: Theme.cardHi
        border.width: 1; border.color: Theme.border
        UiText { id: tipTx; anchors.centerIn: parent; text: tip.text; color: Theme.text; font.pixelSize: SetK.fChip; font.weight: Font.Medium }
    }
}
