// Barra lateral esquerda: abas na lateral (IA, Tradutor, Midia). Painel flutuante colado na borda esquerda.
// Ctrl+O alarga/estreita, Ctrl+PgUp/PgDn troca de aba, Esc fecha.
// IPC:  qs -c mine ipc call left toggle | open | close | go <aba> | ask <palavra>
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import QtQuick
import qs.bar
import qs.config
import qs.frame
import qs.home
import qs.services
import qs.ui

Scope {
    id: root
    readonly property bool open: Settings.leftOpen
    property bool alive: false
    property string tab: "ai"
    property var geo: ({ left: null })        // resultado de Geometry.compute (vem do shell.qml)
    property alias wide: wideProxy.v
    QtObject { id: wideProxy; property bool v: BarState.leftWide; onVChanged: BarState.leftWide = v }

    readonly property var tabs: [
        { id: "ai", label: "Inteligência", icon: "robot" },
        { id: "tr", label: "Tradutor", icon: "translate" },
        { id: "media", label: "Mídia", icon: "music" }
    ]
    IpcHandler {
        target: "left"
        function toggle(): void { Settings.leftOpen = !Settings.leftOpen }
        function open(): void { Settings.leftOpen = true }
        function close(): void { Settings.leftOpen = false }
        function go(t: string): void { root.tab = t; Settings.leftOpen = true }
        function ask(t: string): void { root.tab = "ai"; Settings.leftOpen = true; Ai.send(t) }   // diagnostico (sem espacos)
        function state(): string { return JSON.stringify({ open: Settings.leftOpen, tab: root.tab, wide: root.wide, backend: Ai.backend, model: Ai.model, local: Ai.localState, blocker: Ai.blocker, msgs: Ai.msgs.count, busy: Ai.busy }) }
    }
    onOpenChanged: {
        if (open) { closeTimer.stop(); Settings.launcherOpen = false; Settings.wpPickerOpen = false; Settings.homeOpen = false; alive = true }
        else closeTimer.restart()
    }
    Timer { id: closeTimer; interval: Motion.durationOf("home", true) + 120; onTriggered: root.alive = false }

    function fmt(sec) { sec = Math.max(0, Math.floor(sec || 0)); return Math.floor(sec / 60) + ":" + ("0" + (sec % 60)).slice(-2) }
    // midia (a aba usa o mesmo HomeMedia do painel Inicio)
    readonly property var players: Players.list
    property int playerPick: -1
    readonly property var player: Players.pick(playerPick)

    LazyLoader {
        active: true

        // vive dentro da janela da moldura (FrameHost): vidro e conteudo no mesmo quadro
        Item {
            id: win
            parent: FrameHost.layer
            anchors.fill: parent
            visible: root.alive
            readonly property var screen: Quickshell.screens[0]
            readonly property int focusMode: root.open ? 1 : 0
            readonly property Region inputRegion: root.open ? fullHit : null
            Region { id: fullHit; item: win }
            Component.onCompleted: FrameHost.add(win)
            Component.onDestruction: FrameHost.remove(win)
            // portao: o painel so comeca a andar um quadro depois de ficar visivel (o primeiro quadro com o conteudo a mostra e o mais
            // caro e, dentro da moldura, caia no meio do movimento: um quadro perdido no comeco da abertura)
            property int warmTicks: 0
            onVisibleChanged: { if (visible) { warmTicks = 2; FrameClock.kick() } else BarState.leftGate = false }
            Connections { target: FrameClock; enabled: win.warmTicks > 0; function onTick() { if (--win.warmTicks <= 0) BarState.leftGate = true; else FrameClock.kick() } }
            Connections { target: root; function onOpenChanged() { if (root.open) Qt.callLater(() => { if (root.open) panel.forceActiveFocus() }) } }

            // ---- geometria (mesmo esquema do Inicio; lado fixo: esquerda) ----
            readonly property bool docked: Settings.leftDocked
            readonly property real e: Settings.edge
            readonly property real cw: BarState.leftW
            // tamanho da tela (nao da janela): a janela fechada e 1x1 e so cresce um instante depois de abrir
            readonly property real fw: screen ? screen.width : width
            readonly property real fh: screen ? screen.height : height
            readonly property real ch: Math.min(BarState.leftH, fh - 140)
            property real fprog: root.open ? 1 : 0
            Behavior on fprog { id: fpB; MotionAnim { use: "home"; out: fpB.targetValue < 0.5 } }
            readonly property real pp: docked ? BarState.leftProg : fprog
            readonly property var pk: root.geo.left
            readonly property rect dbox: !pk ? Qt.rect(0, 0, 0, 0) : Qt.rect(pk.rect.x + e + 8, pk.rect.y + (pk.rect.h - ch) / 2, cw, ch)
            readonly property rect fbox: Qt.rect(e + 8, e + 8, Math.min(cw, fw - 60), fh - 2 * (e + 8))
            readonly property rect box: docked ? dbox : fbox
            readonly property real fullDepth: docked && pk ? pk.t : 0
            // + a ponta do vidro elastico (BarState.panelTip): o conteudo vai junto quando o vidro passa do lugar e volta com ele
            readonly property real vis: docked ? Math.max(0, e + (fullDepth - e) * pp) + (pk && pp > 0.01 ? BarState.panelTip : 0) : 0
            readonly property rect clipR: !docked || !pk ? Qt.rect(0, 0, 0, 0) : Qt.rect(0, pk.rect.y, vis, pk.rect.h)
            readonly property real lag: docked ? fullDepth - vis : 0

            MouseArea { anchors.fill: parent; onClicked: Settings.leftOpen = false }

            Item {
                id: holder
                x: win.docked ? win.clipR.x : 0
                y: win.docked ? win.clipR.y : 0
                width: win.docked ? win.clipR.width : win.fw
                height: win.docked ? win.clipR.height : win.fh
                clip: win.docked
                MouseArea { anchors.fill: parent; visible: win.docked }

            Item {
                id: inner
                x: -holder.x - win.lag + (win.docked ? 0 : -(1 - win.pp) * 40)
                y: -holder.y
                width: win.fw; height: win.fh
                opacity: win.docked ? Math.max(0, Math.min(1, win.pp * 4)) : Math.max(0, Math.min(1, win.pp * 1.6))

            Rectangle {
                id: panel
                x: win.box.x; y: win.box.y
                width: win.box.width; height: win.box.height
                radius: win.docked ? 0 : Settings.homeRadius + 6
                color: win.docked ? "transparent" : Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Settings.glass ? Math.min(1, Settings.glassOpacityEff / 100 + 0.08) : 1)
                border.width: win.docked ? 0 : 1; border.color: Theme.border
                focus: true
                Keys.onEscapePressed: Settings.leftOpen = false
                Keys.onPressed: ev => {
                    const i = root.tabs.findIndex(t => t.id === root.tab), n = root.tabs.length
                    if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_O) { root.wide = !root.wide; ev.accepted = true }
                    else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_PageDown) { root.tab = root.tabs[(i + 1) % n].id; ev.accepted = true }
                    else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_PageUp) { root.tab = root.tabs[(i + n - 1) % n].id; ev.accepted = true }
                }
                MouseArea { anchors.fill: parent }

                Rectangle {
                    id: rail
                    z: 5   // as dicas das abas passam por cima do cabecalho e da pagina
                    x: 12; y: 12; width: 56; height: parent.height - 24
                    radius: 16; color: Theme.glc(Theme.card, 1.15)   // so o tom separa o trilho
                    // destaque da aba que desliza ate a escolhida (como em caelestia e end4); a ponta da frente chega antes e a de tras
                    // alcanca depois: o destaque estica no caminho e se recolhe, como uma gota (so duas propriedades animadas)
                    Rectangle {
                        id: railSel
                        readonly property int idx: Math.max(0, root.tabs.findIndex(t => t.id === root.tab))
                        readonly property real target: 7 + idx * 48
                        property real a: 7               // ponta de cima (sem binding: a direcao precisa ser lida antes de mover)
                        property real b: 49              // ponta de baixo
                        property bool down: false
                        Component.onCompleted: { a = target; b = target + 42 }
                        onTargetChanged: { down = target > a; a = target; b = target + 42 }
                        readonly property var lead: [0.2, 0.9, 0.3, 1, 1, 1]       // ponta da frente: sai rapida
                        readonly property var trail: [0.6, 0, 0.25, 1, 1, 1]       // ponta de tras: demora a arrancar
                        Behavior on a { NumberAnimation { duration: railSel.down ? 460 : 220; easing.type: Easing.BezierSpline; easing.bezierCurve: railSel.down ? railSel.trail : railSel.lead } }
                        Behavior on b { NumberAnimation { duration: railSel.down ? 220 : 460; easing.type: Easing.BezierSpline; easing.bezierCurve: railSel.down ? railSel.lead : railSel.trail } }
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: a; width: 42; height: b - a; radius: 12
                        color: Theme.accent
                    }
                    Column {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 }
                        spacing: 6
                        Repeater {
                            model: root.tabs
                            delegate: Rectangle {
                                id: rt
                                required property var modelData
                                readonly property bool on: root.tab === modelData.id
                                width: 42; height: 42; radius: 12
                                color: cover < 0.5 && rtm.containsMouse ? Theme.cardHi : "transparent"   // a aba atual fica sobre o destaque deslizante
                                Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 140 } }
                                // o icone acende conforme o destaque passa por cima dele (quanto da pilula o cobre), nao na hora do clique
                                readonly property real cover: Math.max(0, Math.min(1, (Math.min(railSel.b, 7 + y + 42) - Math.max(railSel.a, 7 + y)) / 42))
                                UiIcon { anchors.centerIn: parent; name: rt.modelData.icon; size: 20; color: Qt.tint(rtm.containsMouse ? Theme.text : Theme.muted, Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, rt.cover)) }
                                MouseArea { id: rtm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = rt.modelData.id
                                    onContainsMouseChanged: if (!containsMouse) rt.tipOn = false }
                                // dica de texto (abas so com icone): aparece depois de um instante com o mouse parado em cima
                                property bool tipOn: false
                                Timer { interval: 400; running: rtm.containsMouse && !rt.tipOn; onTriggered: rt.tipOn = true }
                                Rectangle {
                                    x: rt.width + 12; anchors.verticalCenter: parent.verticalCenter
                                    width: tipL.implicitWidth + 20; height: 28; radius: 8
                                    color: Theme.cardHi; border.width: 1; border.color: Theme.border
                                    opacity: rt.tipOn ? 1 : 0; visible: opacity > 0
                                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                    UiText { id: tipL; anchors.centerIn: parent; text: rt.modelData.label; color: Theme.text; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                    Rectangle {   // alargar / estreitar
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                        width: 42; height: 42; radius: 12
                        color: wm.containsMouse ? Theme.cardHi : "transparent"
                        UiIcon { anchors.centerIn: parent; name: "swap_horizontal"; size: 20; color: root.wide ? Theme.accent : (wm.containsMouse ? Theme.text : Theme.muted) }
                        MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.wide = !root.wide }
                    }
                }

                Item {
                    id: header
                    anchors { left: rail.right; leftMargin: 14; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
                    height: 36
                    UiText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.tabs.find(t => t.id === root.tab) ?? root.tabs[0]).label
                        color: Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold
                    }
                    UiButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; kind: "ghost"; onClicked: Settings.leftOpen = false }
                }

                Loader {
                    id: pageL
                    active: root.alive   // descarrega a aba (letras, timers da Midia) so depois do painel fechar de vez
                    anchors { left: rail.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: header.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12 }
                    sourceComponent: ({ ai: pAi, tr: pTr, media: pMedia })[root.tab] ?? pAi
                    onLoaded: if (root.open) fadeIn.restart()
                    OpacityAnimator { id: fadeIn; target: pageL; from: 0.78; to: 1; duration: 120; easing.type: Easing.OutCubic }
                }
                Component { id: pAi; LeftAi { } }
                Component { id: pTr; LeftTranslator { } }
                Component { id: pMedia; HomeMedia { home: root } }
            }
            }
            }
        }
    }
}
