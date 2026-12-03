// Escolha do tom de cor (widgets e outras partes): bolinhas com as cores reais do tema agora.
// Valores: global (segue o padrao da pagina Widgets), auto (pelo brilho do wallpaper), primary / secondary / tertiary
// (familias da paleta: cor, versao suave e texto sobre ela), neutral (so o texto do tema), custom (cor escolhida),
// wall0..wall7 (cores de verdade do wallpaper, linha "Do wallpaper"; mudam junto com ele).
import QtQuick
import qs.config

Column {
    id: ts
    property string label: "Cor"
    property string value: "auto"
    property bool allowGlobal: false
    property color custom: "#ffffff"
    signal picked(string v)
    spacing: 6

    readonly property var opts: (allowGlobal ? [["global", "Padrão"]] : []).concat([
        ["auto", "Automática"], ["primary", "Destaque"], ["secondary", "Secundária"], ["tertiary", "Terciária"], ["neutral", "Neutra"], ["custom", "Minha cor"]])

    UiText { visible: ts.label !== ""; text: ts.label; color: Theme.text; font.pixelSize: 13 }
    Flow {
        width: ts.width
        spacing: 6
        Repeater {
            model: ts.opts
            delegate: Item {
                id: sw
                required property var modelData
                readonly property string v: modelData[0]
                readonly property bool on: ts.value === v
                readonly property var fam: Theme.family(v)
                width: 62; height: 58
                // bolinha: metade com a cor principal, metade com a versao suave (o fundo do cartao nesse tom)
                Item {
                    id: dot
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 2
                    width: 32; height: 32
                    Rectangle { anchors.fill: parent; anchors.margins: -3; radius: width / 2; color: "transparent"; border.width: 2; border.color: sw.on ? Theme.accent : (sm.containsMouse ? Theme.border : "transparent") }
                    Rectangle {
                        id: disc
                        readonly property color c1: sw.v === "auto" ? "#f4f0f7" : sw.v === "neutral" ? Theme.card : sw.v === "custom" ? ts.custom : sw.v === "global" ? Theme.card : sw.fam.cont
                        readonly property color c2: sw.v === "auto" ? "#1b1a21" : sw.v === "neutral" ? Theme.text : sw.v === "custom" ? ts.custom : sw.v === "global" ? Theme.card : sw.fam.main
                        anchors.fill: parent; radius: width / 2
                        border.width: 1; border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                        // metade de cada cor (parada dura no gradiente: o arredondamento e respeitado)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: disc.c1 }
                            GradientStop { position: 0.499; color: disc.c1 }
                            GradientStop { position: 0.501; color: disc.c2 }
                            GradientStop { position: 1.0; color: disc.c2 }
                        }
                        UiIcon { visible: sw.v === "global"; anchors.centerIn: parent; name: "link"; size: 15; color: Theme.text }
                    }
                }
                UiText {
                    anchors { horizontalCenter: parent.horizontalCenter; top: dot.bottom; topMargin: 5 }
                    text: sw.modelData[1]; color: sw.on ? Theme.text : Theme.muted
                    font.pixelSize: 11; font.weight: sw.on ? Font.DemiBold : Font.Normal
                }
                MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ts.picked(sw.v) }
            }
        }
    }
    // cores que existem no wallpaper (nao as calculadas pelo Material You)
    Column {
        visible: ThemeColors.wall.length > 0
        width: ts.width
        spacing: 6
        UiText { text: "Do wallpaper"; color: Theme.muted; font.pixelSize: 12 }
        Flow {
            width: ts.width
            spacing: 8
            Repeater {
                model: ThemeColors.wall
                delegate: Rectangle {
                    id: wd
                    required property string modelData
                    required property int index
                    readonly property bool on: ts.value === "wall" + index
                    width: 30; height: 30; radius: 15
                    color: modelData
                    border.width: 1; border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                    Rectangle { anchors.fill: parent; anchors.margins: -4; radius: width / 2; color: "transparent"; border.width: 2; border.color: wd.on ? Theme.accent : (wm.containsMouse ? Theme.border : "transparent") }
                    UiIcon { visible: wd.on; anchors.centerIn: parent; name: "check"; size: 14; color: (0.299 * wd.color.r + 0.587 * wd.color.g + 0.114 * wd.color.b) > 0.55 ? "#1b1a21" : "white" }
                    MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ts.picked("wall" + wd.index) }
                }
            }
        }
    }
}
