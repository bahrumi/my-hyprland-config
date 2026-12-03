// Escolha do fundo do widget em miniaturas: cada opcao desenha um cartao pequeno sobre o wallpaper de agora.
import QtQuick
import qs.config
import qs.ui
import qs.wallpaper

Flow {
    id: cs
    property string value: "auto"
    signal picked(string v)
    spacing: 6
    Repeater {
        model: [["frost", "Fosco"], ["none", "Sem fundo"]]
        delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property bool on: cs.value === modelData[0]
            readonly property string st: modelData[0]
            width: (cs.width - 6) / 2
            height: 62; radius: 10
            color: on ? Theme.tint(0.14) : (tm.containsMouse ? Theme.cardHi : Theme.track)
            border.width: on ? 2 : 1; border.color: on ? Theme.accent : Theme.border
            // mini wallpaper: o de agora (sem imagem, um tom do tema)
            Rectangle {
                id: wall
                x: 5; y: 5; width: parent.width - 10; height: 32; radius: 6
                color: Theme.cardHi
                RoundImage {
                    anchors.fill: parent; radius: 6
                    source: Wallpaper.current !== "" ? Wallpaper.thumbUrl(Wallpaper.current) : ""
                    sourceSize: Qt.size(240, 96)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.64; height: 20; radius: 5
                    visible: tile.st !== "none"
                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.48)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.3)
                    // fosco: faixas desfocadas por baixo do cartao
                    Rectangle { anchors { fill: parent; margins: 3 } radius: 3; color: Qt.rgba(1, 1, 1, 0.12) }
                    Rectangle { x: 5; y: parent.height / 2 - 1; width: parent.width * 0.5; height: 2; radius: 1; color: Theme.text; opacity: 0.7 }
                }
                // sem fundo: so o texto solto
                Rectangle { visible: tile.st === "none"; anchors.centerIn: parent; width: parent.width * 0.4; height: 3; radius: 1.5; color: "white" }
            }
            UiText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 } text: tile.modelData[1]
                color: tile.on ? Theme.accent : Theme.muted; font.pixelSize: 11; font.weight: Font.DemiBold }
            MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cs.picked(tile.modelData[0]) }
        }
    }
}
