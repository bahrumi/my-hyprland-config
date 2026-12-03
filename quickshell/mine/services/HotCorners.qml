// Cantos ativos: um quadradinho invisivel em cada canto escolhido (pagina Inicio). O mouse parado nele pelo tempo de
// Settings.hotCornerDelay faz a acao (abrir o Inicio, o launcher, a visao geral, mostrar a area de trabalho...).
pragma Singleton

import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.desktop
import qs.panels

Singleton {
    id: root
    readonly property var actions: [
        ["", "Nada"], ["home", "Início"], ["left", "Barra lateral esquerda"], ["launcher", "Launcher"], ["overview", "Visão geral"], ["desktop", "Ver a área de trabalho"],
        ["picker", "Seletor de wallpaper"], ["settings", "Configurações"], ["power", "Menu de energia"], ["lock", "Bloquear"], ["night", "Luz noturna"]
    ]
    function run(a) {
        if (a === "home") Settings.homeOpen = !Settings.homeOpen
        else if (a === "left") Settings.leftOpen = !Settings.leftOpen
        else if (a === "launcher") Settings.launcherOpen = !Settings.launcherOpen
        else if (a === "picker") Settings.wpPickerOpen = !Settings.wpPickerOpen
        else if (a === "settings") Settings.settingsOpen = !Settings.settingsOpen
        else if (a === "overview") Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "overview", "toggle"])
        else if (a === "desktop") DeskState.peek = !DeskState.peek
        else if (a === "power") Power.menuOpen = true
        else if (a === "lock") Power.lock()
        else if (a === "night") NightLight.toggle()
    }
    readonly property var corners: ["tl", "tr", "bl", "br"]
    // zona existe quando o canto tem acao, ou (cantos de baixo) quando a roda esta ligada: brilho no esquerdo (so com backlight), volume no direito
    function wanted(c) { return !!(Settings.hotCorners || {})[c] || (Settings.hotCornerWheel && c[0] === "b" && (c[1] === "r" || Brightness.available)) }

    Variants {
        model: Settings.hotCornerHideFs && Settings.fsActive ? [] : root.corners.filter(c => root.wanted(c))
        delegate: PanelWindow {
            id: cw
            screen: Quickshell.screens[0]   // cantos da tela principal
            required property string modelData
            readonly property string act: (Settings.hotCorners || {})[modelData] ?? ""
            anchors { top: modelData[0] === "t"; bottom: modelData[0] === "b"; left: modelData[1] === "l"; right: modelData[1] === "r" }
            implicitWidth: Math.max(1, Settings.hotCornerW); implicitHeight: Math.max(1, Settings.hotCornerH)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "mine-corner"
            Rectangle { anchors.fill: parent; visible: Settings.hotCornerVisualize; color: Theme.tint(0.35); border.width: 1; border.color: Theme.accent }
            // uma acao por visita: depois de disparar, so rearma ao sair da zona (alternar abre e fecha com a mao tremendo)
            property bool fired: false
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: { cw.fired = false; if (!Settings.hotCornerClick && cw.act !== "") fire.restart() }
                onExited: { fire.stop(); cw.fired = false }
                onPositionChanged: if (!Settings.hotCornerClick && cw.act !== "" && !cw.fired && !fire.running) fire.restart()
                onClicked: if (Settings.hotCornerClick) root.run(cw.act)
            }
            // roda do mouse nos cantos de baixo: brilho (esquerda) / volume (direita)
            WheelHandler {
                enabled: Settings.hotCornerWheel && cw.modelData[0] === "b"
                onWheel: e => {
                    const up = e.angleDelta.y > 0
                    if (cw.modelData[1] === "l") Brightness.step(up ? 0.05 : -0.05)
                    else { const a = Osd.sink ? Osd.sink.audio : null; if (a) a.volume = Math.max(0, Math.min(Settings.volMax / 100, a.volume + (up ? 0.05 : -0.05))) }
                }
            }
            Timer { id: fire; interval: Math.max(1, Settings.hotCornerDelay); onTriggered: { cw.fired = true; root.run(cw.act) } }
        }
    }
}
