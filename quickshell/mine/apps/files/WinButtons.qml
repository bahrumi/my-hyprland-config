// Botoes da janela (minimizar, maximizar, fechar) no estilo da Minebar do shell (Configuracoes > Janelas > Barra de botoes,
// exportado em Theme.bars): o Arquivos desenha a propria barra, com as abas, e fica sem a Minebar. Mesmas cores, tamanhos e
// ordem de HyprConf.barsLua/barsLive; sem foco, os circulos ficam cinza; "so ao passar o mouse" e os icones do macOS tambem.
import QtQuick
import QtQuick.Shapes

Row {
    id: wb
    signal minimize
    signal maximize
    signal close
    property bool barHovered: false        // o mouse esta na barra (botoes so ao passar o mouse)
    readonly property var cfg: Theme.bars || ({})
    readonly property string style: cfg.style || "glass"
    readonly property bool mac: style === "mac"
    readonly property bool icons: style === "icons"
    readonly property bool plain: mac && cfg.macColors === "none"
    readonly property bool atLeft: cfg.side === "left"
    readonly property int h: cfg.height || 32
    readonly property int size: mac ? Math.round(h * 0.42) : Math.round(h * 0.56)
    readonly property bool active: Window.active
    readonly property color ink: Theme.light ? "#2a2a2e" : "#ececf0"
    readonly property color neutral: Theme.light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.13)
    readonly property color idle: Theme.light ? Qt.rgba(0, 0, 0, 0.15) : Qt.rgba(1, 1, 1, 0.18)
    readonly property int gap: mac ? 7 : 8
    readonly property real edgeInset: (h - size) / 2
    height: h
    opacity: !cfg.hover || barHovered || hov.hovered ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.dur(140); easing.type: Easing.OutCubic } }
    HoverHandler { id: hov }

    // cor de cada botao: macOS classico (vermelho, amarelo, verde), macOS do tema (erro, terciario, principal), cores do tema
    // (o recipiente principal) ou o circulo neutro
    function bg(k: string): color {
        if (icons) return "transparent"
        if (!active) return idle
        if (mac && !plain) {
            if (cfg.macColors === "theme") return k === "close" ? Theme.danger : k === "max" ? Theme.accent : Theme.tertiary
            return k === "close" ? "#ff5f57" : k === "max" ? "#28c840" : "#febc2e"
        }
        if (style === "theme") return Qt.rgba(Theme.container.r, Theme.container.g, Theme.container.b, 0.9)
        return neutral
    }
    function fg(k: string): color {
        if (mac && !plain) {
            if (cfg.macColors === "theme") return Qt.rgba(0, 0, 0, 0.53)
            return k === "close" ? Qt.rgba(0.30, 0, 0, 0.6) : k === "max" ? Qt.rgba(0, 0.2, 0, 0.6) : Qt.rgba(0.35, 0.23, 0, 0.6)
        }
        if (style === "theme") return Theme.containerInk
        return ink
    }

    Repeater {
        model: wb.atLeft ? ["close", "min", "max"] : ["min", "max", "close"]
        delegate: Item {
            id: btn
            required property string modelData
            required property int index
            readonly property real leftPad: index === 0 && wb.atLeft ? wb.edgeInset : wb.gap / 2
            readonly property real rightPad: index === 2 && !wb.atLeft ? wb.edgeInset : wb.gap / 2
            width: leftPad + wb.size + rightPad
            height: wb.h

            // A celula recebe o clique ate a borda da janela. So o disco encolhe ao pressionar.
            Rectangle {
                id: disk
                x: btn.leftPad; y: wb.edgeInset
                width: wb.size; height: width; radius: width / 2
                color: wb.bg(btn.modelData)
                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                scale: ma.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Rectangle { anchors.fill: parent; radius: parent.radius; visible: ma.containsMouse; color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12) }

                // Os tres sinais compartilham o centro (5, 5), inclusive quando o disco tem diametro impar.
                Shape {
                    x: (disk.width - width) / 2
                    y: (disk.height - height) / 2
                    width: 10; height: 10
                    scale: (wb.mac ? 8 : Math.round(wb.size * 0.62)) / 10
                    visible: !wb.mac || hov.hovered
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: wb.fg(btn.modelData); strokeWidth: 1.6; fillColor: "transparent"
                        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: btn.modelData === "min" ? "M1.5 5 H8.5"
                                : btn.modelData === "close" ? "M2 2 L8 8 M8 2 L2 8"
                                : "M4 1.5 H1.5 V4 M6 1.5 H8.5 V4 M8.5 6 V8.5 H6 M4 8.5 H1.5 V6"
                        }
                    }
                }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                onClicked: btn.modelData === "close" ? wb.close() : btn.modelData === "max" ? wb.maximize() : wb.minimize()
                onContainsMouseChanged: Tips.show(btn, containsMouse ? (btn.modelData === "close" ? "Fechar" : btn.modelData === "max" ? "Maximizar" : "Minimizar") : "")
            }
        }
    }
}
