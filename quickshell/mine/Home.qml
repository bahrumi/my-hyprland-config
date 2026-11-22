// Painel "Inicio": abas na lateral (Inicio, Midia, Audio, Sistema, Conexao, Bluetooth).
// Acoplado a moldura (sai da borda como o launcher) ou flutuante, conforme Settings.home*.
// IPC:  qs -c mine ipc call home toggle | open | close | go <aba>
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick

Scope {
    id: root
    property var geo: ({ home: null })        // resultado de Geometry.compute (vem do shell.qml)
    readonly property bool open: Settings.homeOpen
    property bool alive: false
    property string tab: Settings.homeLastTab
    onTabChanged: if (tab !== Settings.homeLastTab) Settings.homeLastTab = tab
    property int scrollReq: 0
    property bool editMode: false   // editando os botoes rapidos
    property string dialog: ""      // janelinha aberta sobre a aba ("night")

    readonly property var tabs: [
        { id: "home", label: "Início", icon: "home" },
        { id: "media", label: "Mídia", icon: "music" },
        { id: "notifs", label: "Notificações", icon: "bell" },
        { id: "agenda", label: "Agenda", icon: "calendar" },
        { id: "audio", label: "Áudio", icon: "volume" },
        { id: "system", label: "Sistema", icon: "chip" },
        { id: "net", label: "Conexão", icon: "wifi" },
        { id: "vpn", label: "VPN", icon: "shield" },
        { id: "bt", label: "Bluetooth", icon: "bluetooth" }
    ]

    IpcHandler {
        target: "home"
        function toggle(): void { Settings.homeOpen = !Settings.homeOpen }
        function open(): void { Settings.homeOpen = true }
        function close(): void { Settings.homeOpen = false }
        function go(t: string): void { root.tab = t; Settings.homeOpen = true }
        function edit(): void { root.tab = "home"; root.editMode = !root.editMode; Settings.homeOpen = true }   // edicao dos botoes rapidos
        function popup(name: string): void { root.dialog = name === "off" ? "" : name; Settings.homeOpen = true }
        function scroll(y: int): void { root.scrollReq = y }   // diagnostico: rola a aba atual
    }
    onOpenChanged: {
        if (open) { closeTimer.stop(); Settings.launcherOpen = false; Settings.wpPickerOpen = false; Settings.leftOpen = false; alive = true }
        else closeTimer.restart()
    }
    Timer { id: closeTimer; interval: Motion.durationOf("home", true) + 120; onTriggered: { root.alive = false; root.dialog = ""; root.editMode = false } }

    function fmt(sec) { sec = Math.max(0, Math.floor(sec || 0)); return Math.floor(sec / 60) + ":" + ("0" + (sec % 60)).slice(-2) }
    function bytes(b) {
        b = b || 0
        if (b >= 1073741824) return SysInfo.num(b / 1073741824, 1) + " GiB"
        if (b >= 1048576) return SysInfo.num(b / 1048576, 0) + " MiB"
        return SysInfo.num(b / 1024, 0) + " KiB"
    }
    function rate(b) {
        b = b || 0
        if (b >= 1048576) return SysInfo.num(b / 1048576, 1) + " MB/s"
        if (b >= 1024) return SysInfo.num(b / 1024, 0) + " KB/s"
        return Math.round(b) + " B/s"
    }
    function dur(sec) {
        sec = Math.floor(sec || 0)
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
        return (d > 0 ? d + " d " : "") + (h > 0 ? h + " h " : "") + m + " min"
    }

    // As abas Inicio e Sistema compartilham a amostra dos widgets da area de trabalho.
    readonly property string activeTab: tabs.some(item => item.id === tab) ? tab : "home"
    readonly property bool needsStats: alive && (activeTab === "home" || activeTab === "system")
    readonly property var sys: needsStats ? SysInfo.d : ({})
    readonly property var st: needsStats ? SysInfo.info : ({})
    onNeedsStatsChanged: {
        if (needsStats) SysInfo.use()
        else SysInfo.release()
    }
    Component.onDestruction: if (needsStats) SysInfo.release()

    // ---- perfil de energia e enderecos IP ----
    property string profile: "balanced"
    property var ips: ({})
    Process { id: pProf; command: ["powerprofilesctl", "get"]; stdout: StdioCollector { onStreamFinished: root.profile = text.trim() || "balanced" } }
    Process {
        id: pIp
        command: ["sh", "-c", "ip -4 -o addr show scope global | awk '{print $2\" \"$4}'"]
        stdout: StdioCollector { onStreamFinished: { const m = {}; text.trim().split("\n").forEach(l => { const p = l.split(" "); if (p.length > 1) m[p[0]] = p[1].split("/")[0] }); root.ips = m } }
    }
    // gateway e IP publico: so quando a aba Conexao pede (uma consulta, guardada por 10 min)
    property string gateway: ""
    property string pubIp: ""
    property real pubAt: 0
    Process {
        id: pGw
        command: ["sh", "-c", "ip route show default | awk '{print $3; exit}'"]
        stdout: StdioCollector { onStreamFinished: root.gateway = text.trim() }
    }
    Process {
        id: pPub
        command: ["curl", "-s", "-m", "5", "https://api.ipify.org"]
        stdout: StdioCollector { onStreamFinished: { const t = text.trim(); if (/^[0-9a-fA-F:.]{3,45}$/.test(t)) { root.pubIp = t; root.pubAt = Date.now() } } }
    }
    function netDetails() {
        pGw.running = false; pGw.running = true
        if (Date.now() - pubAt > 600000 && !pPub.running) pPub.running = true
    }
    Timer {
        interval: 5000; repeat: true; triggeredOnStart: true
        running: root.alive && root.activeTab === "home"
        onTriggered: if (!pProf.running) pProf.running = true
    }
    Timer {
        interval: 5000; repeat: true; triggeredOnStart: true
        running: root.alive && root.activeTab === "net"
        onTriggered: if (!pIp.running) pIp.running = true
    }

    Process { id: pAct }
    function run(cmd) { pAct.command = cmd; pAct.running = false; pAct.running = true }
    readonly property var profileNames: ({ "balanced": "Equilibrado", "performance": "Desempenho", "power-saver": "Economia" })
    function cycleProfile() {
        const next = { "balanced": "performance", "performance": "power-saver", "power-saver": "balanced" }[root.profile] ?? "balanced"
        root.profile = next
        run(["powerprofilesctl", "set", next])
    }

    // ---- midia ----
    readonly property var players: Players.list
    property int playerPick: -1   // -1 = automatico (preferido, tocando ou o ultimo que tocou)
    readonly property var player: Players.pick(playerPick)

    // ---- audio ----
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: nodes.filter(n => n.audio && !n.isSink && !n.isStream)
    // apps tocando som: no Quickshell os streams de saida (Stream/Output/Audio) tem isSink = true
    readonly property var streams: nodes.filter(n => n.audio && n.isStream && n.type === PwNodeType.AudioOutStream)
    // apps gravando / ouvindo o microfone (Stream/Input/Audio)
    readonly property var inStreams: nodes.filter(n => n.audio && n.isStream && n.type === PwNodeType.AudioInStream)
    PwObjectTracker { objects: root.alive ? root.nodes.filter(n => n.audio) : [] }
    function nodeName(n) { return n ? (n.description || n.nickname || n.name || "?") : "" }
    // nome de um app do mixer: nome do app (ou descricao / nome do no) e, se houver, " • titulo da midia"
    function appLabel(n) {
        const p = n.properties || {}
        const base = p["application.name"] || n.description || n.name || "App"
        return base + (p["media.name"] ? " • " + p["media.name"] : "")
    }
    function appIcon(n) {
        const p = n.properties || {}
        return Icons.path(p["application.icon-name"] || "", "") || Icons.app(p["application.process.binary"] || p["application.name"] || p["node.name"] || "")
    }
    function volIcon(a) { return !a || a.muted ? "volumeOff" : (a.volume > 0.66 ? "volume" : (a.volume > 0.25 ? "volumeMed" : "volumeLow")) }

    // ---- rede ----
    readonly property var netDevs: Networking.devices.values
    readonly property var wifiDev: netDevs.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wiredDev: netDevs.find(d => d.type === DeviceType.Wired && d.connected) ?? netDevs.find(d => d.type === DeviceType.Wired) ?? null
    readonly property var wifiNets: wifiDev ? wifiDev.networks.values : []
    readonly property var wifiCur: wifiNets.find(n => n.connected) ?? null

    // ---- bluetooth ----
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDevs: bt ? bt.devices.values : []
    readonly property var btConnected: btDevs.filter(d => d.connected)

    // criada uma vez e so mostrada/escondida (criar o painel inteiro na hora travava 1-2 quadros da animacao)
    LazyLoader {
        active: true

        PanelWindow {

            screen: Quickshell.screens[0]   // tela principal: a moldura que abre este painel fica nela (sem isso nasceria na tela em foco)
            id: win
            // fica sempre mapeada (esconder com visible recriava a janela inteira a cada abertura); fechada: sem mouse, sem teclado, nada desenhado
            mask: root.open ? null : noInput
            Region { id: noInput }
            Component.onCompleted: contentItem.visible = Qt.binding(() => root.alive)
            Connections { target: root; function onOpenChanged() { if (root.open) Qt.callLater(() => { if (root.open) panel.forceActiveFocus() }) } }
            // fechada: encolhe para 1x1 (tela cheia parada gastava memoria de video e composicao a toa); 1,5 s depois de fechar,
            // para o encolhimento (~50 ms na thread da interface) nunca cair no fim da animacao nem numa reabertura rapida
            property bool big: false
            Connections { target: root; function onAliveChanged() { if (root.alive) { shrinkT.stop(); win.big = true } else shrinkT.restart() } }
            Timer { id: shrinkT; interval: 1500; onTriggered: win.big = false }
            // portao do BarState: o painel so anima depois do primeiro quadro com a janela ja grande (o quadro do redimensionamento
            // atrasava bem no comeco, onde o movimento e mais rapido); fecha quando ela volta a 1x1
            onBigChanged: if (!big) BarState.homeGate = false
            Connections {
                target: win.contentItem.Window.window
                enabled: win.big && !BarState.homeGate
                function onFrameSwapped() { if (win.contentItem.width > 1) BarState.homeGate = true }
            }
            Timer { running: win.big && !BarState.homeGate; interval: 150; onTriggered: BarState.homeGate = true }   // garantia
            anchors { left: true; top: true; right: win.big; bottom: win.big }
            implicitWidth: 1; implicitHeight: 1
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            WlrLayershell.namespace: "mine-home"

            // ---- geometria (mesmo esquema do launcher) ----
            readonly property bool docked: Settings.homeDocked
            readonly property string side: Settings.homeSide
            readonly property real e: Settings.edge
            readonly property real cw: BarState.homeW
            readonly property real ch: BarState.homeH
            property real fprog: root.open ? 1 : 0
            Behavior on fprog { id: fpB; MotionAnim { use: "home"; out: fpB.targetValue < 0.5 } }
            readonly property real pp: docked ? BarState.homeProg : fprog
            readonly property var pk: root.geo.home
            readonly property rect dbox: !pk ? Qt.rect(0, 0, 0, 0) : (
                side === "top" ? Qt.rect(pk.rect.x + (pk.rect.w - cw) / 2, pk.rect.y + e + 8, cw, ch)
                : side === "bottom" ? Qt.rect(pk.rect.x + (pk.rect.w - cw) / 2, pk.rect.y + 12, cw, ch)
                : side === "left" ? Qt.rect(pk.rect.x + e + 8, pk.rect.y + (pk.rect.h - ch) / 2, cw, ch)
                : Qt.rect(pk.rect.x + 12, pk.rect.y + (pk.rect.h - ch) / 2, cw, ch))
            // tamanho da tela (nao da janela): a janela fechada e 1x1 e so cresce um instante depois de abrir
            readonly property real fw: screen ? screen.width : width
            readonly property real fh: screen ? screen.height : height
            readonly property rect fbox: Qt.rect((fw - cw) / 2, (fh - ch) / 2 + (1 - pp) * 18, cw, ch)
            readonly property rect box: docked ? dbox : fbox
            readonly property real fullDepth: docked && pk ? pk.t : 0
            // + a ponta do vidro elastico (BarState.panelTip): o conteudo vai junto quando o vidro passa do lugar e volta com ele
            readonly property real vis: docked ? Math.max(0, e + (fullDepth - e) * pp) + (pk && pp > 0.01 ? BarState.panelTip : 0) : 0
            readonly property rect clipR: !docked || !pk ? Qt.rect(0, 0, 0, 0)
                : side === "top" ? Qt.rect(pk.rect.x, 0, pk.rect.w, vis)
                : side === "bottom" ? Qt.rect(pk.rect.x, fh - vis, pk.rect.w, vis)
                : side === "left" ? Qt.rect(0, pk.rect.y, vis, pk.rect.h)
                : Qt.rect(fw - vis, pk.rect.y, vis, pk.rect.h)
            readonly property real lag: docked ? fullDepth - vis : 0

            MouseArea { anchors.fill: parent; onClicked: Settings.homeOpen = false }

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
                    x: -holder.x + (win.side === "left" ? -win.lag : (win.side === "right" ? win.lag : 0))
                    y: -holder.y + (win.side === "top" ? -win.lag : (win.side === "bottom" ? win.lag : 0))
                    width: win.fw; height: win.fh
                    opacity: win.docked ? Math.max(0, Math.min(1, win.pp * 4)) : Math.max(0, Math.min(1, win.pp * 1.6))

                    Rectangle {
                        id: panel
                        x: win.box.x; y: win.box.y
                        width: win.box.width; height: win.box.height
                        radius: win.docked ? 0 : Settings.homeRadius + 6
                        color: win.docked ? "transparent" : Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Settings.glass ? Math.min(1, Settings.glassOpacityEff / 100 + 0.08) : 1)
                        border.width: win.docked ? 0 : 1; border.color: Theme.border
                        scale: win.docked ? 1 : 0.94 + 0.06 * win.pp
                        transformOrigin: Item.Top
                        focus: true
                        Keys.onEscapePressed: { if (root.dialog !== "") root.dialog = ""; else Settings.homeOpen = false }
                        Keys.onTabPressed: { const i = root.tabs.findIndex(t => t.id === root.tab); root.tab = root.tabs[(i + 1) % root.tabs.length].id }
                        MouseArea { anchors.fill: parent }

                        // ---------- abas (lateral) ----------
                        Rectangle {
                            id: rail
                            z: 2   // as dicas dos icones saem para a direita: o trilho fica acima do conteudo
                            x: 12; y: 12; width: 56; height: parent.height - 24
                            radius: 16
                            color: Theme.glc(Theme.card, 1.15)   // so o tom separa o trilho (sem borda junto, como no resto do guia)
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
                                        Behavior on color { enabled: !ThemeColors.fading; ColorAnimation { duration: 140 } }
                                        // o icone acende conforme o destaque passa por cima dele (quanto da pilula o cobre), nao na hora do clique
                                        readonly property real cover: Math.max(0, Math.min(1, (Math.min(railSel.b, 7 + y + 42) - Math.max(railSel.a, 7 + y)) / 42))
                                        UiIcon { anchors.centerIn: parent; name: rt.modelData.icon; size: 20; color: Qt.tint(rtm.containsMouse ? Theme.text : Theme.muted, Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, rt.cover)) }
                                        MouseArea { id: rtm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = rt.modelData.id }
                                        Rectangle {   // nome da aba ao passar o mouse
                                            id: rtTip
                                            visible: rtm.containsMouse
                                            z: 50
                                            x: parent.width + 8; y: (parent.height - height) / 2
                                            width: rtTipT.implicitWidth + 20; height: 28; radius: 8
                                            color: Theme.bg; border.width: 1; border.color: Theme.border
                                            UiText { id: rtTipT; anchors.centerIn: parent; text: rt.modelData.label; color: Theme.text; font.pixelSize: 12; font.weight: Font.Medium }
                                        }
                                    }
                                }
                            }
                            Rectangle {   // energia (abre o menu)
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: gearBtn.top; bottomMargin: 6 }
                                width: 42; height: 42; radius: 12
                                color: pwm.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18) : "transparent"
                                UiIcon { anchors.centerIn: parent; name: "power"; size: 20; color: pwm.containsMouse ? Theme.danger : Theme.muted }
                                MouseArea { id: pwm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Power.menuOpen = true }
                                Rectangle { visible: pwm.containsMouse; z: 50; x: parent.width + 8; y: 7; width: pwT.implicitWidth + 20; height: 28; radius: 8; color: Theme.bg; border.width: 1; border.color: Theme.border
                                    UiText { id: pwT; anchors.centerIn: parent; text: "Energia"; color: Theme.text; font.pixelSize: 12; font.weight: Font.Medium } }
                            }
                            Rectangle {
                                id: gearBtn
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                                width: 42; height: 42; radius: 12
                                color: gm.containsMouse ? Theme.cardHi : "transparent"
                                UiIcon { anchors.centerIn: parent; name: "cog"; size: 20; color: gm.containsMouse ? Theme.text : Theme.muted }
                                MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Settings.settingsOpen = true }
                                Rectangle { visible: gm.containsMouse; z: 50; x: parent.width + 8; y: 7; width: gT.implicitWidth + 20; height: 28; radius: 8; color: Theme.bg; border.width: 1; border.color: Theme.border
                                    UiText { id: gT; anchors.centerIn: parent; text: "Configurações"; color: Theme.text; font.pixelSize: 12; font.weight: Font.Medium } }
                            }
                        }

                        // ---------- cabecalho ----------
                        Item {
                            id: header
                            anchors { left: rail.right; leftMargin: 14; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
                            height: 36
                            UiText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (root.tabs.find(t => t.id === root.tab) ?? root.tabs[0]).label
                                color: Theme.text; font.pixelSize: 18; font.weight: Font.Bold
                            }
                            UiButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; kind: "ghost"; onClicked: Settings.homeOpen = false }
                        }

                        // ---------- conteudo da aba ----------
                        Loader {
                            id: pageL
                            anchors { left: rail.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: header.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12 }
                            sourceComponent: ({ home: pHome, media: pMedia, notifs: pNotifs, agenda: pAgenda, audio: pAudio, system: pSystem, net: pNet, vpn: pVpn, bt: pBt })[root.activeTab]
                            onLoaded: if (root.open) fadeIn.restart()
                            Connections { target: root; function onScrollReqChanged() { if (pageL.item && pageL.item.contentY !== undefined) pageL.item.contentY = root.scrollReq } }
                            OpacityAnimator { id: fadeIn; target: pageL; from: 0.78; to: 1; duration: 120; easing.type: Easing.OutCubic }
                        }
                        // janelinha sobre a aba (clique fora fecha)
                        Rectangle {
                            visible: root.dialog !== ""
                            anchors { left: rail.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: header.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12 }
                            radius: 14
                            color: Qt.rgba(0, 0, 0, 0.5)
                            MouseArea { anchors.fill: parent; onClicked: root.dialog = "" }
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 24, 440); height: Math.min(parent.height - 16, dlgItem.implicitHeight)
                                radius: 16; clip: true
                                color: Theme.bg
                                border.width: 0
                                MouseArea { anchors.fill: parent }
                                NightDialog { id: dlgItem; visible: root.dialog === "night"; anchors.fill: parent; onCloseRequested: root.dialog = "" }
                            }
                        }
                        Component { id: pHome; HomeMain { home: root } }
                        Component { id: pMedia; HomeMedia { home: root } }
                        Component { id: pAudio; HomeAudio { home: root } }
                        Component { id: pSystem; HomeSystem { home: root } }
                        Component { id: pNet; HomeNet { home: root } }
                        Component { id: pVpn; HomeVpn { home: root } }
                        Component { id: pBt; HomeBt { home: root } }
                        Component { id: pNotifs; HomeNotifs { home: root } }
                        Component { id: pAgenda; HomeAgenda { home: root } }
                    }
                }
            }
        }
    }
}
