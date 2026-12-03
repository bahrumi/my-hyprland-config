// Visao geral dos workspaces (inspirada no overview do end4): grade de workspaces na proporcao do monitor, com as
// janelas de cada um em miniatura ao vivo (ScreencopyView) e o icone do app. Clique numa janela: vai ate ela;
// clique no fundo de um workspace: vai para ele; arraste uma janela para outro workspace: ela muda de lugar.
// Esc ou clique fora fecha. Abrir: ipc overview toggle (ou a acao "Visão geral" no launcher).
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs.config
import qs.services
import qs.ui
import qs.wallpaper

Scope {
    id: root
    property bool open: false
    IpcHandler {
        target: "overview"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function close(): void { root.open = false }
    }
    onOpenChanged: if (open) { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces() }
    function hypr(lua) { Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(" + lua + ")"]) }
    function goWs(id) { hypr('hl.dsp.focus({ workspace = ' + id + ' })'); open = false }
    function goWin(addr) { hypr('hl.dsp.focus({ window = "address:' + addr + '" })'); hypr('hl.dsp.window.alter_zorder({ mode = "top", window = "address:' + addr + '" })'); open = false }
    function closeWin(addr) { hypr('hl.dsp.window.close({ window = "address:' + addr + '" })'); Qt.callLater(Hyprland.refreshToplevels) }
    function moveWin(addr, ws) { hypr('hl.dsp.window.move({ workspace = ' + ws + ', follow = false, window = "address:' + addr + '" })'); Qt.callLater(Hyprland.refreshToplevels) }

    LazyLoader {
        active: Settings.overviewOn

        PanelWindow {

            screen: Quickshell.screens[0]   // tela principal: a moldura que abre este painel fica nela (sem isso nasceria na tela em foco)
            id: win
            // sempre mapeada (mapear trava a interface por 40-60 ms): fechada, so o conteudo some e o mouse passa direto;
            // as miniaturas ao vivo das janelas so existem enquanto esta aberta
            // parada fica com 1x1 px num canto e cresce ao abrir; encolher custa ~25 ms, entao so depois de um tempo parada
            readonly property bool want: root.open
            property bool big: false
            onWantChanged: if (want) { shrinkT.stop(); big = true } else shrinkT.restart()
            Timer { id: shrinkT; interval: 1500; onTriggered: win.big = false }
            anchors { left: true; top: true; right: big; bottom: big }
            implicitWidth: 1; implicitHeight: 1
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: root.open ? null : noInput
            Region { id: noInput }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "mine-overview"
            property real k: 0
            Component.onCompleted: contentItem.visible = Qt.binding(() => root.open)
            Connections { target: root; function onOpenChanged() { kB.enabled = root.open; win.k = root.open ? 1 : 0; if (!root.open) { win.tipWr = null; win.dragAddr = ""; win.dropWs = -1 } } }
            Behavior on k { id: kB; MotionAnim { use: "home" } }

            readonly property var mon: Hyprland.monitors.values.find(m => screen && m.name === screen.name) ?? Hyprland.focusedMonitor   // a janela fica na tela principal: mostra os workspaces dela
            readonly property real mw: mon && mon.width ? mon.width : width
            readonly property real mh: mon && mon.height ? mon.height : height
            readonly property int cols: Settings.overviewCols
            readonly property int rows: Settings.overviewRows
            readonly property real gap: 16
            readonly property real fitW: Math.min(((screen ? screen.width : width) * 0.9 - (cols - 1) * gap) / cols, (((screen ? screen.height : height) * 0.82 - (rows - 1) * gap) / rows) * mw / mh)
            readonly property real cardW: Settings.overviewScale > 0 ? Math.min(fitW, mw * Settings.overviewScale / 100) : fitW
            function wsAt(r, c) { return base + (Settings.overviewBtt ? rows - 1 - r : r) * cols + (Settings.overviewRtl ? cols - 1 - c : c) + 1 }
            readonly property real cardH: cardW * mh / mw
            readonly property real sc: cardW / mw
            readonly property int activeWs: mon && mon.activeWorkspace ? mon.activeWorkspace.id : 1
            // com mais de uma tela os workspaces andam de 10 em 10 por tela (como na barra); a pagina e a que contem o atual
            readonly property int grp: Quickshell.screens.length > 1 ? Math.floor((activeWs - 1) / 10) * 10 : 0
            readonly property int base: grp + Math.floor((activeWs - grp - 1) / (cols * rows)) * cols * rows
            readonly property var wins: Hyprland.toplevels.values.filter(t => t.lastIpcObject && t.lastIpcObject.workspace && t.lastIpcObject.mapped !== false)
            // o fundo e escurecido: no tema claro o destaque e escuro demais para ler sobre ele
            readonly property color accOnDark: Settings.themeOn && Settings.themeModeEff === "light" ? Qt.lighter(Theme.accent, 1.6) : Theme.accent
            property string dragAddr: ""
            property int dropWs: -1
            property var tipWr: null     // janela sob o mouse (dica com titulo e classe)

            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.6 * Math.min(1, win.k)) }
            MouseArea { anchors.fill: parent; onClicked: root.open = false }
            Item {
                focus: true
                Keys.onEscapePressed: root.open = false
                Keys.onPressed: e => {
                    const n = e.key - Qt.Key_1
                    if (n >= 0 && n < 9) { root.goWs(win.base + n + 1); e.accepted = true }
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) { root.hypr('hl.dsp.focus({ workspace = ' + Math.max(1, win.activeWs + (e.key === Qt.Key_Left ? -1 : 1)) + ' })'); e.accepted = true }
                }
            }

            Grid {
                id: grid
                anchors.centerIn: parent
                columns: win.cols
                spacing: win.gap
                scale: 0.92 + 0.08 * Math.min(1, win.k)
                opacity: Math.min(1, win.k * 1.5)
                Repeater {
                    model: win.cols * win.rows
                    delegate: Rectangle {
                        id: ws
                        required property int index
                        readonly property int wsId: win.wsAt(Math.floor(index / win.cols), index % win.cols)
                        readonly property bool cur: wsId === win.activeWs
                        readonly property var mine: win.wins.filter(t => t.lastIpcObject.workspace.id === wsId)
                        width: win.cardW; height: win.cardH
                        radius: 14
                        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.82)
                        border.width: cur || win.dropWs === wsId ? 2 : 1
                        border.color: win.dropWs === wsId ? win.accOnDark : cur ? Theme.tint(0.8) : Theme.border
                        clip: true
                        // wallpaper de fundo de cada workspace
                        RoundImage {
                            anchors.fill: parent; anchors.margins: 1; radius: 13
                            source: Wallpaper.current !== "" ? Wallpaper.thumbUrl(Wallpaper.current) : ""
                            sourceSize: Qt.size(320, 180)
                            dim: 0.35
                            opacity: 0.85
                        }
                        UiText { anchors { left: parent.left; top: parent.top; margins: 8 } text: ws.wsId; color: ws.cur ? win.accOnDark : Qt.rgba(1, 1, 1, 0.7); font.pixelSize: 13; font.weight: Font.Bold; z: 5 }
                        MouseArea { anchors.fill: parent; onClicked: root.goWs(ws.wsId) }
                        Repeater {
                            model: root.open ? ws.mine : []
                            delegate: Rectangle {
                                id: wr
                                required property var modelData
                                readonly property var o: modelData.lastIpcObject
                                readonly property real ox: ((o.at ? o.at[0] : 0) - (win.mon ? win.mon.x : 0)) * win.sc
                                readonly property real oy: ((o.at ? o.at[1] : 0) - (win.mon ? win.mon.y : 0)) * win.sc
                                x: ox; y: oy   // arrastar quebra a ligacao; ao soltar ela volta
                                width: Math.max(20, (o.size ? o.size[0] : 100) * win.sc); height: Math.max(14, (o.size ? o.size[1] : 60) * win.sc)
                                radius: 6
                                color: Theme.card
                                border.width: wm.containsMouse ? 2 : 1; border.color: wm.containsMouse ? win.accOnDark : Qt.rgba(1, 1, 1, 0.18)
                                clip: true
                                z: dm.drag.active ? 100 : 1
                                ScreencopyView {
                                    anchors.fill: parent; anchors.margins: 1
                                    captureSource: wr.modelData.wayland ?? null
                                    live: true
                                }
                                Image {
                                    anchors.centerIn: parent
                                    width: Math.min(36, parent.width * 0.4, parent.height * 0.6); height: width
                                    source: Icons.app(wr.o.class || "")
                                    sourceSize: Qt.size(72, 72)
                                    opacity: 0.9
                                }
                                MouseArea {
                                    id: dm
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    drag.target: wr
                                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    onPressed: win.dragAddr = wr.o.address
                                    onPositionChanged: if (drag.active) { const p = mapToItem(grid, mouseX, mouseY); const c = Math.floor(p.x / (win.cardW + win.gap)), r = Math.floor(p.y / (win.cardH + win.gap)); win.dropWs = c >= 0 && c < win.cols && r >= 0 && r < win.rows ? win.wsAt(r, c) : -1 }
                                    onReleased: {
                                        if (drag.active || win.dropWs > 0) { if (win.dropWs > 0 && win.dropWs !== ws.wsId) root.moveWin(wr.o.address, win.dropWs); wr.x = Qt.binding(() => wr.ox); wr.y = Qt.binding(() => wr.oy) }
                                        win.dropWs = -1; win.dragAddr = ""
                                    }
                                    onClicked: mouse => { if (mouse.button === Qt.MiddleButton) root.closeWin(wr.o.address); else root.goWin(wr.o.address) }
                                }
                                HoverHandler { id: wm; onHoveredChanged: { if (hovered) win.tipWr = wr; else if (win.tipWr === wr) win.tipWr = null } }
                            }
                        }
                    }
                }
            }
            // dica da janela sob o mouse: titulo e classe (some ao arrastar)
            Rectangle {
                id: tip
                readonly property var t: win.tipWr
                visible: !!t && win.dragAddr === "" && tipTxt.text !== ""
                readonly property point pos: t ? t.mapToItem(null, 0, 0) : Qt.point(0, 0)
                x: Math.max(8, Math.min(win.width - width - 8, pos.x + (t ? t.width : 0) / 2 - width / 2))
                y: Math.max(8, pos.y - height - 6)
                width: tipTxt.implicitWidth + 20; height: tipTxt.implicitHeight + 12
                radius: 10; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96); border.width: 1; border.color: Theme.border
                z: 200
                UiText {
                    id: tipTxt
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 340); elide: Text.ElideRight
                    text: tip.t ? ((tip.t.modelData.title || tip.t.o.title || "") + (tip.t.o.class ? "\n" + tip.t.o.class : "")) : ""
                    color: Theme.text; font.pixelSize: 12
                    lineHeightMode: Text.ProportionalHeight; lineHeight: 1.1
                }
            }
            UiText {
                anchors { horizontalCenter: parent.horizontalCenter; top: grid.bottom; topMargin: 18 }
                opacity: Math.min(1, win.k)
                text: "Clique para ir · arraste uma janela para outro workspace · 1–9 e ←/→ trocam · botão do meio fecha a janela · Esc fecha"
                color: Qt.rgba(1, 1, 1, 0.75); font.pixelSize: 12
            }
        }
    }
}
