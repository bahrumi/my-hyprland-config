// Botoes da janela (minimizar, maximizar, fechar) no estilo da Minebar do shell (Configuracoes > Janelas > Barra de botoes,
// exportado em Theme.bars): o Arquivos desenha a propria barra, com as abas, e fica sem a Minebar. Mesmas cores, tamanhos e
// ordem de HyprConf.barsLua/barsLive; sem foco, os circulos ficam cinza; "so ao passar o mouse" e os icones do macOS tambem.
import QtQuick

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
    spacing: mac ? 7 : 8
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
        delegate: Rectangle {
            id: btn
            required property string modelData
            width: wb.size; height: wb.size; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: wb.bg(modelData)
            Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
            // por cima ao passar o mouse: um veu claro no escuro, escuro no claro
            Rectangle { anchors.fill: parent; radius: parent.radius; visible: ma.containsMouse; color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12) }
            Glyph {
                anchors.centerIn: parent
                name: btn.modelData === "close" ? "close" : btn.modelData === "max" ? "winMax" : "winMin"
                size: wb.mac ? 8 : Math.round(wb.size * 0.62)
                color: wb.fg(btn.modelData)
                visible: !wb.mac || hov.hovered
            }
            scale: ma.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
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
