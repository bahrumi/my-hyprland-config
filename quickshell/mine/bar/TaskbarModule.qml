// Modulo "taskbar" (o dock do shell): apps fixados (Settings.dockPinned) + abertos (janelas do Hyprland por classe).
// Clique: abre o app, ou foca a janela dele (cliques seguidos alternam entre as janelas); meio: abre outra instancia;
// direito: menu (acoes do app, nova janela, mover para o workspace, fixar / desafixar, fechar); Shift + direito fixa direto.
// Arrastar um app fixado muda a ordem (arrastar para longe do dock desafixa). Bolinhas embaixo: quantas janelas abertas. Parar o mouse num app aberto mostra as
// miniaturas das janelas dele (clique foca, X fecha).
// Opcoes: iconSize (px), running (abertos nao fixados), magnify (0-100: ampliacao ao passar o mouse, como no Mac),
// appsButton (botao do launcher no inicio), media (musica tocando no fim), mono (icones monocromaticos),
// ignore (classes escondidas, separadas por espaco; aceita * no fim e /regex/), separator (linhas entre os grupos),
// previews (miniaturas das janelas), spacing (px entre os icones), appsAction (launcher | overview | home), pinButton (alfinete que
// liga / desliga o esconder automatico do dock), mediaText (titulo e botoes no cartao de musica), revealEmpty (BarWindow: mostra o dock
// sozinho quando nao ha janela no workspace).
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects
import qs.config
import qs.left
import qs.services
import qs.terminal
import qs.ui

Item {
    id: root
    property var opts: ({})
    property bool vertical: false
    property string side: "bottom"
    property point origin: Qt.point(0, 0)
    property int barIdx: -1
    readonly property int gap: Math.max(0, Math.min(24, opts.spacing ?? 6))
    readonly property int isz: opts.iconSize ?? 26
    readonly property real mag: Math.max(0, Math.min(100, opts.magnify ?? 35)) / 100
    implicitWidth: vertical ? isz + 8 : list.implicitWidth
    implicitHeight: vertical ? list.implicitHeight : isz + 8

    readonly property var ignore: String(opts.ignore ?? "").trim().split(/\s+/).filter(Boolean).map(p => {
        if (p.length > 2 && p.startsWith("/") && p.endsWith("/")) {
            try { return { regex: new RegExp(p.slice(1, -1), "i") } } catch (e) { return null }
        }
        const prefix = p.endsWith("*")
        return { prefix: prefix, text: (prefix ? p.slice(0, -1) : p).toLowerCase() }
    }).filter(Boolean)
    function ignored(cls) {
        const c = cls.toLowerCase()
        return ignore.some(p => p.regex ? p.regex.test(cls) : (p.prefix ? c.startsWith(p.text) : c === p.text))
    }
    // classe e endereco sem depender do lastIpcObject, que so chega quando o Quickshell rele a lista de janelas: a janela recem-aberta
    // vinha sem classe, ficava fora da dock e, minimizada, sem caminho de volta
    function clsOf(t) { return (t.lastIpcObject && t.lastIpcObject.class) || (t.wayland && t.wayland.appId) || "" }
    function addrOf(t) { return "0x" + t.address }
    readonly property var wins: Hyprland.toplevels.values.filter(t => { const c = clsOf(t); return c !== "" && !ignored(c) })
    // os .desktop sao lidos depois do shell subir (no boot, ainda mais): o dock refaz a busca quando a lista chega
    readonly property int entriesN: DesktopEntries.applications.values.length
    function entryOf(cls) { entriesN; return DesktopEntries.heuristicLookup(cls) }
    function keyOf(cls) { const e = entryOf(cls); return e ? e.id : cls.toLowerCase() }
    readonly property var pinnedIds: Settings.list(Settings.dockPinned)
    // "terminal" fixado: o terminal padrao (Configuracoes > Terminal), com o icone generico; agrupa as janelas dele, seja qual for
    readonly property bool termPinned: pinnedIds.indexOf("terminal") >= 0
    readonly property var termKeys: [(Terminal.cur.dsk || "").replace(/\.desktop$/, ""), Terminal.term || "", Terminal.id || ""].map(x => x.toLowerCase()).filter(x => x !== "")
    readonly property var termEntry: ({ id: "terminal", name: "Terminal", icon: "utilities-terminal", actions: [], execute: () => AppCmds.run("terminal") })
    function entryFor(id, cls) { return id === "terminal" ? termEntry : (DesktopEntries.byId(id) ?? entryOf(cls ?? id)) }
    readonly property var apps: {
        const byId = new Map(), byClass = new Map()
        const out = pinnedIds.map(id => {
            const app = { id: id, pinned: true, wins: [] }
            if (!byId.has(id)) byId.set(id, app)
            return app
        })
        for (const t of wins) {
            const cls = clsOf(t)
            if (!byClass.has(cls)) {
                const id = keyOf(cls)
                const isTerminal = termPinned && (termKeys.includes(cls.toLowerCase()) || termKeys.includes(id.toLowerCase()))
                byClass.set(cls, isTerminal ? "terminal" : id)
            }
            const k = byClass.get(cls)
            let a = byId.get(k)
            if (!a) {
                if (root.opts.running === false) continue
                a = { id: k, pinned: false, wins: [] }
                byId.set(k, a)
                out.push(a)
            }
            a.wins.push(t)
            a.cls = cls
        }
        return out
    }
    function hypr(lua) { Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(" + lua + ")"]) }
    function togglePin(id) { const l = pinnedIds.slice(), i = l.indexOf(id); if (i >= 0) l.splice(i, 1); else l.push(id); Settings.dockPinned = l }
    // menu de contexto (cartao "appmenu" do BarPopup)
    function menuFor(a, e, rc) {
        const items = [{ header: e ? e.name : (a.cls ?? a.id) }]
        const acts = e && e.actions ? Array.from(e.actions) : []
        for (const ac of acts) items.push({ text: ac.name, icon: "chevRight", fn: () => ac.execute() })
        if (acts.length) items.push({ sep: true })
        items.push({ text: "Abrir nova janela", icon: "plus", fn: () => { if (e) e.execute() } })
        if (a.wins.length) {
            items.push({ sep: true }, { header: "Mover para o workspace" })
            items.push({ wsrow: true, fn: n => hypr('hl.dsp.window.move({ workspace = ' + n + ', window = "address:' + addrOf(a.wins[0]) + '" })') })
        }
        items.push({ sep: true })
        items.push({ text: a.pinned ? "Desafixar do dock" : "Fixar no dock", icon: a.pinned ? "pinOff" : "pin", fn: () => togglePin(a.id) })
        if (a.wins.length) items.push({ text: a.wins.length > 1 ? "Fechar todas as janelas" : "Fechar a janela", icon: "close", danger: true,
            fn: () => { for (const t of a.wins) hypr('hl.dsp.window.close({ window = "address:' + addrOf(t) + '" })') } })
        const req = { kind: "appmenu", bar: root.barIdx, side: root.side, rect: rc, items: items, opts: ({}) }
        BarState.popPending = req
        BarState.pop = req
    }
    // arrastar para reorganizar: o icone segue o mouse e os outros fixados abrem espaco onde ele vai cair
    property int dragIdx: -1
    property int dropIdx: -1
    function movePinned(id, delta) {
        const l = pinnedIds.slice(), i = l.indexOf(id)
        if (i < 0) return
        const j = Math.max(0, Math.min(l.length - 1, i + delta))
        if (j === i) return
        l.splice(i, 1); l.splice(j, 0, id); Settings.dockPinned = l
    }
    // lampada magica (plugin minebars): o centro de cada icone na tela, por endereco de janela, para o minimizar levar a janela ate
    // ele. Manda depois de mudancas de janela (com folga) e so quando algo mudou; cada dock (tela e barra) manda o proprio conjunto
    readonly property string genieKey: (QsWindow.window && QsWindow.window.screen ? QsWindow.window.screen.name : "") + "/" + barIdx
    property string genieSent: ""
    function sendGenie() {
        const w = QsWindow.window
        if (!HyprSync.barsLoaded || !w || !w.screen || !w.contentItem) return
        const ox = w.screen.x + (w.margins ? w.margins.left : 0), oy = w.screen.y + (w.margins ? w.margins.top : 0)
        const at = it => {
            const p = it.mapToItem(w.contentItem, it.width / 2, it.height / 2)
            return "{ x = " + Math.round(ox + p.x) + ", y = " + Math.round(oy + p.y) + ", size = " + Math.round(isz) + " }"
        }
        let t = ""
        for (let k = 0; k < appRep.count; k++) {
            const d = appRep.itemAt(k)
            if (d) for (const tl of d.modelData.wins) if (tl.address) t += '["' + addrOf(tl) + '"] = ' + at(d.cellItem) + ", "
        }
        const lua = "{ " + t + "default = " + at(list) + " }"
        if (lua === genieSent) return
        genieSent = lua
        Quickshell.execDetached(["hyprctl", "eval", "if hl.plugin and hl.plugin.minebars and hl.plugin.minebars.genie_targets then hl.plugin.minebars.genie_targets('"
            + genieKey + "', " + lua + ") end"])
    }
    Timer { id: genieT; interval: 500; onTriggered: root.sendGenie() }
    onAppsChanged: genieT.restart()
    Connections {
        target: HyprSync
        function onBarsGenChanged() { root.genieSent = ""; genieT.restart() }   // plugin (re)carregado: o conjunto se perdeu
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode"].indexOf(event.name) >= 0) genieT.restart() }
    }

    property var cycle: ({})
    // minimizar pela dock: com o plugin das janelas tradicionais vai com a lampada magica; sem ele, direto para o special:min
    function minimize(t) {
        const w = '"address:' + addrOf(t) + '"'
        Quickshell.execDetached(["hyprctl", "eval", HyprSync.barsLoaded ? "hl.plugin.minebars.minimize(" + w + ")"
            : "hl.dispatch(hl.dsp.window.move({ workspace = 'special:min', follow = false, window = " + w + " }))"])
    }
    // traz o app para a frente sem minimizar (arrastar um arquivo e segurar sobre o icone): a janela mais recente, de volta do
    // special:min se estava minimizada, com foco e por cima das outras
    function raise(a) {
        if (!a.wins.length) return
        const t = a.wins.find(x => x.activated) ?? a.wins[0], w = '"address:' + addrOf(t) + '"'
        const wsName = String(t.workspace ? t.workspace.name : (t.lastIpcObject && t.lastIpcObject.workspace ? t.lastIpcObject.workspace.name : ""))
        const here = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace ? Hyprland.focusedMonitor.activeWorkspace.id : 0
        const back = wsName.startsWith("special:min") && here ? "hl.dispatch(hl.dsp.window.move({ workspace = " + here + ", follow = false, window = " + w + " }))\n" : ""
        Quickshell.execDetached(["hyprctl", "eval", back + "hl.dispatch(hl.dsp.focus({ window = " + w + " }))\nhl.dispatch(hl.dsp.window.alter_zorder({ mode = 'top', window = " + w + " }))"])
    }
    function activate(a) {
        if (!a.wins.length) { const e = entryFor(a.id); if (e) e.execute(); return }
        // a janela do app ja esta na tela com o foco: o clique minimiza (como no Windows); o proximo traz de volta. A minimizada
        // continua "ativa" ate o foco ir para outra janela (com o workspace vazio, nao vai): sem olhar o workspace, o segundo clique
        // minimizava de novo em vez de trazer de volta
        const act = a.wins.find(t => t.activated && !String(t.workspace ? t.workspace.name : "").startsWith("special:min"))
        if (act) { minimize(act); return }
        const i = ((cycle[a.id] ?? -1) + 1) % a.wins.length
        const c = Object.assign({}, cycle); c[a.id] = i; cycle = c
        const t = a.wins[i], w = '"address:' + addrOf(t) + '"'
        // minimizada (janelas tradicionais: workspace especial "min"): volta para o workspace atual antes de focar
        const wsName = String(t.workspace ? t.workspace.name : (t.lastIpcObject && t.lastIpcObject.workspace ? t.lastIpcObject.workspace.name : ""))
        const here = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace ? Hyprland.focusedMonitor.activeWorkspace.id : 0
        const back = wsName.startsWith("special:min") && here ? "hl.dispatch(hl.dsp.window.move({ workspace = " + here + ", follow = false, window = " + w + " }))\n" : ""
        // focar so nao basta com janelas soltas: a janela ficava atras das outras; traz para a frente tambem
        Quickshell.execDetached(["hyprctl", "eval", back + "hl.dispatch(hl.dsp.focus({ window = " + w + " }))\nhl.dispatch(hl.dsp.window.alter_zorder({ mode = 'top', window = " + w + " }))"])
    }

    // ampliacao: posicao do mouse ao longo do dock
    property real mouseAlong: -1
    HoverHandler {
        onPointChanged: root.mouseAlong = root.vertical ? point.position.y : point.position.x
        onHoveredChanged: if (!hovered) root.mouseAlong = -1
    }
    function scaleAt(center) {
        if (mouseAlong < 0 || mag <= 0) return 1
        const d = Math.abs(center - mouseAlong) / (isz * 2.2)
        return 1 + mag * Math.max(0, 1 - d * d)
    }

    Grid {
        id: list
        columns: root.vertical ? 1 : 99
        spacing: root.gap
        verticalItemAlignment: Grid.AlignVCenter
        horizontalItemAlignment: Grid.AlignHCenter

        // botao de apps (abre o launcher)
        Item {
            visible: !!root.opts.appsButton
            width: root.isz + 8; height: root.isz + 8
            Rectangle {
                anchors.centerIn: parent
                width: root.isz; height: root.isz; radius: root.isz * 0.3
                color: abm.containsMouse ? Theme.tint(0.3) : Theme.tint(0.16)
                UiIcon { anchors.centerIn: parent; name: "apps"; size: root.isz * 0.55; color: Theme.accent }
            }
            MouseArea { id: abm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const a = root.opts.appsAction ?? "launcher"
                    if (a === "overview") Actions.run("overview")
                    else if (a === "home") Settings.homeOpen = !Settings.homeOpen
                    else Settings.launcherOpen = !Settings.launcherOpen
                } }
            TipHover { text: "Todos os apps"; side: root.side; origin: root.origin }
        }

        Rectangle {   // linha depois do botao de apps
            visible: !!root.opts.separator && !!root.opts.appsButton
            width: root.vertical ? root.isz : 1.5; height: root.vertical ? 1.5 : root.isz - 4
            color: Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.25)
        }

        Repeater {
            id: appRep
            model: root.apps
            delegate: Item {
                id: app
                required property var modelData
                required property int index
                readonly property Item cellItem: cell   // lampada magica: o centro do icone na tela
                readonly property var e: (root.entriesN, root.entryFor(modelData.id, modelData.cls))
                readonly property bool focused: modelData.wins.some(t => t.activated)
                readonly property bool sepBefore: !!root.opts.separator && index === root.pinnedIds.length && index > 0
                readonly property real gapBefore: sepBefore ? 12 : 0
                // centro sem ampliacao (estavel: nao depende do tamanho dos vizinhos ja ampliados)
                readonly property real nominal: (root.opts.appsButton ? root.isz + 8 + root.gap + (root.opts.separator ? 1.5 + root.gap : 0) : 0) + index * (root.isz + 8 + root.gap) + (root.opts.separator && index >= root.pinnedIds.length && root.pinnedIds.length > 0 ? 12 : 0) + (root.isz + 8) / 2
                readonly property real s: root.scaleAt(nominal)
                // a celula nao cresce com a ampliacao (so o icone): o dock mudava de largura, a barra o recentralizava,
                // o mouse "andava" em relacao a ele e a ampliacao tremia
                readonly property real cellLen: root.isz + 8
                readonly property real step: root.isz + 8 + root.gap
                // durante um arrasto: os fixados entre a origem e o destino andam uma casa para abrir o espaco
                readonly property real shift: root.dragIdx < 0 || index === root.dragIdx || !modelData.pinned ? 0
                    : root.dragIdx < index && index <= root.dropIdx ? -step
                    : root.dropIdx <= index && index < root.dragIdx ? step : 0
                property real shiftAnim: shift
                Behavior on shiftAnim { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                width: root.vertical ? root.isz + 8 : cellLen + gapBefore
                height: root.vertical ? cellLen + gapBefore : root.isz + 8
                Rectangle {
                    visible: app.sepBefore
                    x: root.vertical ? 4 : 4; y: root.vertical ? 4 : 6
                    width: root.vertical ? root.isz : 1.5; height: root.vertical ? 1.5 : root.isz - 4
                    color: Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.25)
                }
                Item {
                    id: cell
                    x: root.vertical ? 0 : app.gapBefore + (app.cellLen - width) / 2
                    y: root.vertical ? app.gapBefore + (app.cellLen - height) / 2 : 0
                    width: root.isz + 8; height: root.isz + 8
                    Rectangle {
                        anchors.fill: parent; radius: 9
                        color: app.focused ? Qt.rgba(Settings.accent.r, Settings.accent.g, Settings.accent.b, 0.22) : (am.containsMouse || spring.containsDrag ? Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.12) : "transparent")
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                    Image {
                        anchors.centerIn: parent
                        width: root.isz; height: root.isz
                        sourceSize: Qt.size(root.isz * 3, root.isz * 3)
                        mipmap: true   // a 3x reduzido sem mipmap o filtro pula pixels (bordas serrilhadas)
                        source: Icons.path(app.e && app.e.icon ? app.e.icon : (app.modelData.cls ?? app.modelData.id), "application-x-executable")
                        scale: (am.pressed ? 0.88 : 1) * (root.mag > 0 ? app.s : (am.containsMouse ? 1.14 : 1))
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        // ampliado: cresce para longe da borda (como no Mac)
                        transformOrigin: root.side === "bottom" ? Item.Bottom : root.side === "top" ? Item.Top : root.side === "left" ? Item.Left : Item.Right
                        opacity: app.modelData.wins.length || am.containsMouse ? 1 : 0.75
                        layer.enabled: !!root.opts.mono
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Settings.textColor; brightness: 0.35 }
                    }
                    // janelas abertas: um traco so, centrado no icone e colado no lado de fora da barra (como o Windows 11):
                    // ponto = 1 janela, traco = varias, traco longo no destaque = app focado. Varias bolinhas lado a lado
                    // entravam no icone na barra vertical e saiam tortas
                    Rectangle {
                        readonly property int n: app.modelData.wins.length
                        readonly property real len: app.focused ? 16 : n > 1 ? 9 : 4
                        visible: n > 0
                        width: root.vertical ? 4 : len
                        height: root.vertical ? len : 4
                        radius: 2
                        x: root.vertical ? (root.side === "right" ? parent.width - width : 0) : Math.round((parent.width - width) / 2)
                        y: root.vertical ? Math.round((parent.height - height) / 2) : (root.side === "top" ? 0 : parent.height - height)
                        color: app.focused ? Settings.accent : Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.6)
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                    // arrastar (so fixados): muda a ordem; para longe do dock desafixa. O deslocamento do DragHandler zera quando o
                    // arrasto termina, antes do onActiveChanged: lido ali, dava sempre "mover 0" e o icone voltava ao lugar. Fica
                    // guardado durante o arrasto
                    DragHandler {
                        id: dh
                        enabled: app.modelData.pinned
                        target: null
                        acceptedButtons: Qt.LeftButton
                        property real along: 0
                        property real away: 0
                        onActiveTranslationChanged: {
                            if (!active) return
                            along = root.vertical ? activeTranslation.y : activeTranslation.x
                            away = root.vertical ? activeTranslation.x : activeTranslation.y
                            root.dropIdx = Math.max(0, Math.min(root.pinnedIds.length - 1, app.index + Math.round(along / app.step)))
                        }
                        onActiveChanged: {
                            if (active) { BarState.pop = null; along = 0; away = 0; root.dragIdx = app.index; root.dropIdx = app.index; return }
                            const sgn = root.side === "right" || root.side === "bottom" ? -1 : 1
                            const unpin = Math.abs(away) > root.isz * 2.2 && sgn * away > 0
                            const to = root.dropIdx
                            root.dragIdx = -1; root.dropIdx = -1
                            if (unpin) root.togglePin(app.modelData.id)
                            else if (to >= 0) root.movePinned(app.modelData.id, to - app.index)
                        }
                    }
                    transform: Translate {
                        x: root.vertical ? 0 : (dh.active ? dh.activeTranslation.x : app.shiftAnim)
                        y: root.vertical ? (dh.active ? dh.activeTranslation.y : app.shiftAnim) : 0
                    }
                    z: dh.active ? 10 : 0
                    // arrastar um arquivo (do Arquivos, do navegador) e segurar sobre um app aberto: depois de um instante ele vem para a
                    // frente, para soltar o arquivo nele (como no macOS). Soltar na dock nao faz nada (o arrasto volta para a origem)
                    DropArea {
                        id: spring
                        anchors.fill: parent
                        enabled: app.modelData.wins.length > 0
                        onEntered: springT.restart()
                        onExited: springT.stop()
                        onDropped: springT.stop()
                    }
                    Timer { id: springT; interval: 650; onTriggered: root.raise(app.modelData) }
                    MouseArea {
                        id: am
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => {
                            BarState.pop = null
                            if (m.button === Qt.RightButton && (m.modifiers & Qt.ShiftModifier)) root.togglePin(app.modelData.id)
                            else if (m.button === Qt.RightButton) {
                                const p = cell.mapToItem(null, 0, 0)
                                root.menuFor(app.modelData, app.e, { x: p.x + root.origin.x, y: p.y + root.origin.y, w: cell.width, h: cell.height })
                            }
                            else if (m.button === Qt.MiddleButton) { if (app.e) app.e.execute() }
                            else root.activate(app.modelData)
                        }
                        // miniaturas das janelas (detalhes da barra, tipo "windows")
                        onContainsMouseChanged: {
                            if (!containsMouse) { BarState.popLeave(); return }
                            const p = cell.mapToItem(null, 0, 0)
                            const rc = { x: p.x + root.origin.x, y: p.y + root.origin.y, w: cell.width, h: cell.height }
                            const nm = app.e ? app.e.name : (app.modelData.cls ?? app.modelData.id)
                            // sem janelas (ou sem miniaturas): so o nome do app
                            if (!app.modelData.wins.length || root.opts.previews === false) { BarState.tipEnter(nm, root.side, rc); return }
                            BarState.popEnter({ kind: "windows", bar: root.barIdx, side: root.side, wins: app.modelData.wins, title: app.e ? app.e.name : (app.modelData.cls ?? ""),
                                                rect: { x: p.x + root.origin.x, y: p.y + root.origin.y, w: cell.width, h: cell.height } })
                        }
                    }
                }
            }
        }

        Rectangle {   // linha antes do cartao de musica
            visible: !!root.opts.separator && mcard.visible
            width: root.vertical ? root.isz : 1.5; height: root.vertical ? 1.5 : root.isz - 4
            color: Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.25)
        }
        // musica tocando: capa + tocar/pausar; na horizontal tambem titulo, artista e anterior / proxima (opcao mediaText)
        Item {
            id: mcard
            readonly property var p: Mpris.players.values.find(x => x.isPlaying) ?? Mpris.players.values[0] ?? null
            readonly property bool wide: !root.vertical && root.opts.mediaText !== false
            visible: !!root.opts.media && !!p
            width: root.vertical ? root.isz + 8 : (wide ? root.isz + 8 + txtCol.width + 6 + btns.width : root.isz + 8)
            height: root.vertical ? root.isz + 8 : root.isz + 8
            Item {
                id: art
                width: root.isz + 8; height: root.isz + 8
                RoundImage {
                    anchors.centerIn: parent
                    width: root.isz; height: root.isz; radius: root.isz * 0.3
                    source: mcard.p ? (mcard.p.trackArtUrl || "") : ""
                    sourceSize: Qt.size(96, 96)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: root.isz * 0.55; height: width; radius: width / 2
                    color: Qt.rgba(0, 0, 0, mm.containsMouse ? 0.6 : 0.35)
                    UiIcon { anchors.centerIn: parent; name: mcard.p && mcard.p.isPlaying ? "pause" : "play"; size: parent.width * 0.6; color: "white" }
                }
                MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (mcard.p) mcard.p.togglePlaying() }
            }
            Column {
                id: txtCol
                visible: mcard.wide
                x: art.width + 2
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? 130 : 0
                spacing: -1
                UiText { width: parent.width; elide: Text.ElideRight; text: mcard.p ? (mcard.p.trackTitle || mcard.p.identity) : ""; color: Settings.textColor; font.pixelSize: 12; font.weight: Font.DemiBold }
                UiText { width: parent.width; elide: Text.ElideRight; text: mcard.p ? (mcard.p.trackArtist || "") : ""; color: Settings.textColor; opacity: 0.65; font.pixelSize: 11 }
            }
            Row {
                id: btns
                visible: mcard.wide
                x: art.width + 2 + txtCol.width + 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: [["prev", () => mcard.p.previous()], ["next", () => mcard.p.next()]]
                    delegate: Rectangle {
                        required property var modelData
                        width: 24; height: 24; radius: 12; color: bmm.containsMouse ? Qt.rgba(Settings.textColor.r, Settings.textColor.g, Settings.textColor.b, 0.16) : "transparent"
                        UiIcon { anchors.centerIn: parent; name: modelData[0]; size: 13; color: Settings.textColor }
                        MouseArea { id: bmm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (mcard.p) modelData[1]() }
                    }
                }
            }
        }
        // alfinete: dock sempre visivel (fixo) ou escondido ate o mouse encostar
        Rectangle {
            visible: !!root.opts.pinButton && root.barIdx >= 0
            width: root.isz + 8; height: root.isz + 8
            color: "transparent"
            readonly property bool fixed: root.barIdx >= 0 && Settings.bars[root.barIdx] ? !Settings.bars[root.barIdx].autoHide : true
            Rectangle {
                anchors.centerIn: parent
                width: root.isz; height: root.isz; radius: root.isz * 0.3
                color: pbm.containsMouse ? Theme.tint(0.3) : (parent.fixed ? Theme.tint(0.16) : "transparent")
                UiIcon { anchors.centerIn: parent; name: parent.parent.fixed ? "pin" : "pinOff"; size: root.isz * 0.55; color: parent.parent.fixed ? Theme.accent : Settings.textColor }
            }
            MouseArea { id: pbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { BarState.pop = null; const b = Settings.bars[root.barIdx]; Settings.setBar(root.barIdx, "autoHide", !(b && b.autoHide)) } }
            TipHover { text: parent.fixed ? "Dock fixo (clique para esconder sozinho)" : "Dock escondido (clique para fixar)"; side: root.side; origin: root.origin }
        }
    }
}
