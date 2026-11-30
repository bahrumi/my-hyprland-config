// Alternador de janelas (Alt+Tab), como no Windows e no macOS: as janelas da mais recente para a mais antiga, ja na
// anterior; Tab avanca, Shift+Tab volta, soltar o Alt vai ate a escolhida. Um Alt+Tab rapido troca sem mostrar nada
// (o painel so aparece depois de ~120 ms segurando). Miniatura de cada janela capturada uma vez ao abrir (sem captura
// continua). Cartao escolhido maior, com contorno do destaque (cartoes em tamanhos graduados, ideia do Noctalia).
// Atalhos (quickshell.lua): ALT + TAB -> next, SHIFT + ALT + TAB -> prev, soltar ALT -> commit.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs.config
import qs.services
import qs.ui

Scope {
    id: root
    property bool open: false        // logica (ja trocando a escolha)
    property bool shown: false       // visivel (depois do atraso)
    property var wins: []
    property int sel: 0
    readonly property var cur: wins[sel] ?? null

    // ordem de uso: o shell guarda a propria lista a cada troca de foco (o focusHistoryID do Hyprland so atualiza quando se pede
    // de novo, e a resposta chega depois)
    property var mru: []
    function addrOf(t) { const a = (t && (t.address || (t.lastIpcObject && t.lastIpcObject.address))) || ""; return String(a).replace(/^0x/, "") }
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            const a = root.addrOf(Hyprland.activeToplevel)
            if (a !== "") root.mru = [a].concat(root.mru.filter(x => x !== a)).slice(0, 60)
        }
    }
    function list() {
        // propriedades diretas da janela (o lastIpcObject so enche depois de uma releitura, que chega atrasada)
        const ws = Hyprland.toplevels.values.filter(t => t.workspace && !(t.workspace.name || "").startsWith("special"))
        const rank = t => { const i = root.mru.indexOf(root.addrOf(t)); return i >= 0 ? i : 100 + ((t.lastIpcObject && t.lastIpcObject.focusHistoryID) ?? 99) }
        ws.sort((a, b) => rank(a) - rank(b))
        return ws
    }
    function step(d) {
        if (!open) {
            Hyprland.refreshToplevels()
            wins = list()
            if (wins.length < 2) { wins = []; return }
            sel = d > 0 ? 1 : wins.length - 1
            open = true
            if (Date.now() - pendingCommit < 400) { pendingCommit = 0; commit(); return }   // o "soltar Alt" chegou antes
            showT.restart()
            return
        }
        if (!wins.length) return
        sel = (sel + d + wins.length) % wins.length
        shown = true   // quem continua apertando Tab quer ver
    }
    property double pendingCommit: 0
    function commit() {
        if (!open) { pendingCommit = Date.now(); return }
        const w = cur, addr = w ? "0x" + root.addrOf(w) : ""
        close()
        if (addr !== "0x" && addr) {   // mesmo jeito da Visao geral: foca e traz para cima
            const a = "address:" + addr
            Quickshell.execDetached(["hyprctl", "eval", 'hl.dispatch(hl.dsp.focus({ window = "' + a + '" }))'])
            Quickshell.execDetached(["hyprctl", "eval", 'hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "' + a + '" }))'])
        }
    }
    function close() { showT.stop(); open = false; shown = false }
    Timer { id: showT; interval: 120; onTriggered: if (root.open) root.shown = true }

    IpcHandler {
        target: "switcher"
        function next(): void { root.step(1) }
        function prev(): void { root.step(-1) }
        function commit(): void { root.commit() }
        function cancel(): void { root.close() }
        function info(): string { return JSON.stringify({ open: root.open, shown: root.shown, wins: root.wins.length, sel: root.sel, mru: root.mru.length }) }
    }

    // sempre mapeada (1x1 fechada): mapear na hora de abrir trava a interface ~50 ms
    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        anchors { left: true; top: true; right: big; bottom: big }
        implicitWidth: 1; implicitHeight: 1
        property bool big: false
        Connections { target: root; function onShownChanged() { if (root.shown) { shrinkT.stop(); win.big = true } else shrinkT.restart() } }
        Timer { id: shrinkT; interval: 600; onTriggered: win.big = false }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None   // o Alt continua com o Hyprland (soltar = escolher)
        WlrLayershell.namespace: "mine-switcher"
        mask: Region { item: root.shown ? panel : null }
        Component.onCompleted: contentItem.visible = Qt.binding(() => root.shown || panel.opacity > 0.01)

        readonly property real sw: screen ? screen.width : width
        readonly property real sh: screen ? screen.height : height
        readonly property real cardH: 150
        readonly property real gap: 14

        Rectangle {
            id: panel
            readonly property real wantW: Math.min(win.sw - 120, row.contentWidth + 2 * 22)
            width: Math.max(320, wantW); height: win.cardH + 88
            x: (win.sw - width) / 2; y: (win.sh - height) / 2
            radius: 26
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Settings.glass ? Math.min(1, Settings.glassOpacityEff / 100 + 0.06) : 1)
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: root.shown ? 160 : 110; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: root.shown ? 260 : 110; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 1.3, 0.64, 1, 1, 1] } }

            ListView {
                id: row
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
                height: win.cardH + 8
                orientation: ListView.Horizontal
                spacing: win.gap
                interactive: false
                model: root.shown ? root.wins : []
                currentIndex: root.sel
                onCountChanged: currentIndex = Qt.binding(() => root.sel)   // trocar o modelo zera o indice (e quebrava o vinculo)
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: width / 2 - 120; preferredHighlightEnd: width / 2 + 120
                highlightMoveDuration: 180
                // contorno da escolhida: um so, desliza ate ela
                highlight: Rectangle {
                    radius: 18; color: "transparent"; border.width: 2; border.color: Theme.accent
                    z: 5
                }
                delegate: Item {
                    id: cd
                    required property var modelData
                    required property int index
                    readonly property var o: modelData.lastIpcObject || ({})
                    readonly property real ar: o.size && o.size[1] > 0 ? Math.max(0.6, Math.min(2.4, o.size[0] / o.size[1])) : 1.6
                    readonly property bool on: index === root.sel
                    width: win.cardH * ar * 0.82; height: win.cardH + 8
                    Rectangle {
                        id: thumb
                        anchors.centerIn: parent
                        width: parent.width - 8; height: parent.height - 8
                        radius: 14; color: Theme.card; clip: true
                        scale: cd.on ? 1 : 0.9
                        opacity: cd.on ? 1 : 0.72
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: cd.modelData.wayland ?? null
                            live: false   // uma captura ao abrir (sem custo continuo)
                        }
                        Rectangle {   // icone do app no canto
                            anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
                            width: 34; height: 34; radius: 10; color: Qt.rgba(0, 0, 0, 0.45)
                            Image { anchors.centerIn: parent; width: 24; height: 24; source: Icons.app(cd.o.class || ""); sourceSize: Qt.size(48, 48) }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.sel = cd.index; root.commit() } }
                    }
                }
            }
            UiText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18; bottomMargin: 20 }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                text: root.cur ? (root.cur.title || (root.cur.lastIpcObject && root.cur.lastIpcObject.title) || "") : ""
                color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium
            }
            GlassRim { anchors.fill: parent; z: 100; radius: parent.radius }
        }
    }
}
