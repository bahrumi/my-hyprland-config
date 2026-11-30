// Janela de configuracoes (barra lateral + paginas). Todas as mudancas valem ao vivo e ficam salvas.
// Abra/feche com:  qs -c mine ipc call settings toggle
// Quando o launcher, o seletor ou o Inicio abrem, a janela desliza para fora do caminho deles se couber na tela;
// se nao couber, so some (nao fecha) e volta quando eles fecham.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.services
import qs.settings.pages
import qs.terminal
import qs.ui
import qs.wallpaper

Scope {
    id: root
    readonly property bool open: Settings.settingsOpen
    readonly property bool windowed: Settings.settingsWindowed   // janela normal do Hyprland (senao: camada do shell, que desvia dos paineis)
    property var geo: ({})
    readonly property bool panelOpen: Settings.launcherOpen || Settings.wpPickerOpen || Settings.homeOpen
    // painel acoplado aberto agora (retangulo dele na moldura): a janela tenta desviar dele em vez de sumir
    readonly property var busy: Settings.wpPickerOpen ? geo.picker : (Settings.launcherOpen ? geo.launcher : (Settings.homeOpen ? geo.home : null))
    signal scrollTo(int y)

    IpcHandler {
        target: "settings"
        function toggle(): void { Settings.settingsOpen = !Settings.settingsOpen }
        function open(): void { Settings.settingsOpen = true }
        function close(): void { Settings.settingsOpen = false }
        function isopen(): bool { return root.open }
        function go(p: string): void { Settings.settingsPage = p; Settings.settingsOpen = true }   // abre numa pagina (ids novos ou antigos: theme, wall, look, hypr...)
        function scroll(y: int): void { root.scrollTo(y) }   // rola a pagina aberta (para testes)
        function compose(mode: string): void { Settings.applyComposition(mode) }   // integrated | independent
        function search(q: string): void { Settings.settingsOpen = true; root.searchFor(q) }   // abre ja buscando
        function find(q: string): void { Settings.settingsOpen = true; root.findFor(q) }       // abre direto no melhor resultado
        function pages(): string { return root.allPages.map(p => p.id).join(" ") }                  // ids das paginas (teste rapido)
    }
    // abrir as configuracoes (pelo atalho ou pelo botao do Inicio) fecha os paineis que estiverem abertos
    onOpenChanged: if (open) { if (!windowed) { Settings.launcherOpen = false; Settings.wpPickerOpen = false; Settings.homeOpen = false } alive = true } else if (windowed) alive = false
    property bool alive: false   // janela existe (fica ate a animacao de saida terminar)


    // ---- arquitetura: quatro grupos (Aparencia, Area de trabalho e paineis, Sistema, Conta). Paginas novas usam o kit Set*; as antigas ficam
    // hospedadas na entrada mais proxima ate serem migradas. ids antigos continuam valendo (aliases abaixo).
    readonly property var groups: [
        { label: "Aparência", pages: [
            { id: "start", label: "Visão geral", icon: "home", desc: "O visual de agora e os ajustes rápidos." },
            { id: "theme", label: "Tema e cores", icon: "palette", desc: "Paleta, claro ou escuro, transparência, fontes, cursor e ícones." },
            { id: "looks", label: "Visuais salvos", icon: "layers", desc: "Salvar, aplicar e trocar o visual inteiro." },
            { id: "wall", label: "Wallpaper", icon: "wallpaper", desc: "Imagem de fundo, estilo, transição e o seletor." },
            { id: "anim", label: "Animações", icon: "animation", desc: "Curvas e molas de tudo o que se move." }
        ] },
        { label: "Área de trabalho e painéis", pages: [
            { id: "desktop", label: "Área de trabalho", icon: "view_grid", desc: "Widgets sobre o wallpaper e layouts prontos." },
            { id: "bars", label: "Barras e moldura", icon: "bars", desc: "Onde ficam as barras, o que mostram e a moldura." },
            { id: "panels", label: "Painéis", icon: "dock", desc: "Início, launcher, notificações, visão geral e barra lateral." },
            { id: "win", label: "Janelas", icon: "window", desc: "Hyprland: espaços, bordas, sombras e desfoque." }
        ] },
        { label: "Sistema", pages: [
            { id: "apps", label: "Aplicativos", icon: "apps", desc: "Instalar, remover e abrir ao iniciar." },
            { id: "terminal", label: "Terminal", icon: "console", desc: "Terminal padrão, visual e prompt." },
            { id: "sound", label: "Som", icon: "volume", desc: "Saídas, entradas, volume por aplicativo e equalizador." },
            { id: "net", label: "Rede e Bluetooth", icon: "wifi", desc: "Wi-Fi, cabo, VPN e Bluetooth." },
            { id: "display", label: "Monitores", icon: "monitor", desc: "Resolução, escala, posição, brilho e luz noturna." },
            { id: "input", label: "Mouse e teclado", icon: "mouse", desc: "Velocidade do mouse, layout e repetição do teclado." },
            { id: "keys", label: "Atalhos de teclado", icon: "keyboard", desc: "Ver, criar e mudar atalhos." },
            { id: "power", label: "Energia e sessão", icon: "power", desc: "Bloqueio, inatividade, menu de energia e bateria." },
            { id: "time", label: "Data, hora e idioma", icon: "clockOutline", desc: "Hora, data, fuso horário e idioma." },
            { id: "tools", label: "Ferramentas", icon: "wrench", desc: "Captura, gravação, prateleira e painel de jogo." }
        ] },
        { label: "Conta", pages: [
            { id: "account", label: "Conta e Sobre", icon: "accountCircle", desc: "Seu nome, a máquina e este computador." }
        ] }
    ]
    readonly property var allPages: groups.reduce((a, g) => a.concat(g.pages), [])
    // id antigo -> [entrada nova, cartao para rolar, sub-pagina]
    readonly property var aliases: ({
        overview: ["start"], look: ["theme"], frame: ["bars", "Moldura"], blur: ["win", "Desfoque das janelas"], hypr: ["win"],
        home: ["panels", "", "home"], launcher: ["panels", "", "launcher"], notifications: ["panels", "", "notifications"], more: ["panels", "", "more"],
        system: ["input"], session: ["power"], wallpaper: ["wall"], about: ["account", "Sobre este computador"], profile: ["account"]
    })
    readonly property string curId: (aliases[Settings.settingsPage] ?? [Settings.settingsPage])[0]
    function normalize() {
        const a = aliases[Settings.settingsPage]
        if (!a) return
        if (a[2]) Settings.settingsSub = a[2]
        if (a[1]) Settings.settingsReveal = a[1]
        Settings.settingsPage = a[0]
    }
    Connections { target: Settings; function onSettingsPageChanged() { root.normalize() } }
    Component.onCompleted: normalize()
    function pageInfo(id) { const a = aliases[id]; const k = a ? a[0] : id; return allPages.find(p => p.id === k) ?? null }

    // ---- busca: indice montado a partir das proprias paginas (secoes/cartoes, linhas, interruptores e controles) ----
    // cada pagina e criada uma vez escondida (assincrono), percorrida e destruida; assim o indice nunca fica desatualizado
    property var index: []
    property bool indexing: false
    property string query: ""
    function norm(t) { return String(t ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    readonly property var results: {
        const q = norm(query).trim()
        if (q === "") return []
        const words = q.split(/\s+/)
        const out = []
        for (const e of index) {
            const hay = norm(e.label + " " + e.card + " " + e.desc + " " + e.pageLabel)
            if (!words.every(w => hay.includes(w))) continue
            const l = norm(e.label || e.card)
            const sc = (l.startsWith(q) ? 100 : l.includes(q) ? 60 : 20) + (e.label === "" ? 5 : 0)
            out.push(Object.assign({ score: sc }, e))
        }
        out.sort((a, b) => b.score - a.score)
        return out.slice(0, 40)
    }
    signal searchFor(string q)
    signal findFor(string q)
    readonly property var cur: pageInfo(curId) ?? groups[0].pages[0]

    // ---- paginas e indice de busca (fora da janela: o launcher tambem procura opcoes com ela fechada) ----
    readonly property var comps: ({ start: startC, theme: themeC, wall: wallC, desktop: desktopC, bars: barsC, panels: panelsC, win: winC, anim: animC, looks: looksC,
        keys: keysC, apps: appsC, terminal: terminalC, sound: soundC, net: netC, display: displayC, input: systemC, power: sessionC, time: timeC, tools: toolsC, account: accountC })
    // o que a busca percorre: cada entrada; Paineis vira uma fonte por painel (a sub-pagina vai junto no resultado)
    readonly property var indexSources: allPages.reduce((a, pg) => a.concat(pg.id === "panels"
        ? [{ pg: pg, comp: homeC, sub: "home" }, { pg: pg, comp: launcherC, sub: "launcher" }, { pg: pg, comp: notifC, sub: "notifications" }, { pg: pg, comp: moreC, sub: "more" }]
        : [{ pg: pg, comp: comps[pg.id], sub: "" }]), [])
    Item { id: indexHost; visible: false; width: 760; height: 10 }
    Component { id: startC; PageStart {} }
    Component { id: themeC; PageTheme {} }
    Component { id: wallC; PageWall {} }
    Component { id: desktopC; PageDesktop {} }
    Component { id: barsC; PageBars { geo: root.geo } }
    Component { id: panelsC; PagePanels {} }
    Component { id: homeC; PageHome {} }
    Component { id: launcherC; PageLauncher {} }
    Component { id: notifC; PageNotifications {} }
    Component { id: moreC; PagePanelsMore {} }
    Component { id: winC; PageWin {} }
    Component { id: animC; PageAnim {} }
    Component { id: looksC; PageLooks {} }
    Component { id: systemC; PageInput {} }
    Component { id: sessionC; PagePower {} }
    Component { id: toolsC; PageTools {} }
    Component { id: accountC; PageAccount {} }
    Component { id: keysC; PageKeys {} }
    Component { id: appsC; PageApps {} }
    Component { id: terminalC; PageTerminal {} }
    Component { id: soundC; PageSound {} }
    Component { id: netC; PageNet {} }
    Component { id: displayC; PageDisplay {} }
    Component { id: timeC; PageTime {} }
    function walk(o, card, out, src) {
        if (!o) return
        let c = card
        const base = { page: src.pg.id, sub: src.sub, pageLabel: src.pg.label }
        if (typeof o.title === "string" && o.title !== "" && o.subtitle !== undefined) { c = o.title; out.push(Object.assign({ card: o.title, label: "", desc: o.subtitle ?? "" }, base)) }
        else if (typeof o.label === "string" && o.label.length > 1 && (o.checked !== undefined || o.from !== undefined || o.setRow === true) && c !== "")
            out.push(Object.assign({ card: c, label: o.label, desc: o.description ?? "" }, base))
        if (o.item) walk(o.item, c, out, src)
        for (const ch of o.children ?? []) walk(ch, c, out, src)
    }
    function buildIndex() {
        if (root.index.length || root.indexing) return
        root.indexing = true
        const srcs = root.indexSources.slice()
        const out = []
        const next = () => {
            const src = srcs.shift()
            if (!src) {   // sem repetidos (o mesmo controle pode existir em grupos escondidos da pagina)
                const seen = {}
                root.index = out.filter(e => { const k = e.page + "|" + e.sub + "|" + e.card + "|" + e.label; if (seen[k]) return false; seen[k] = true; return true })
                root.indexing = false
                return
            }
            const inc = src.comp.incubateObject(indexHost, { width: 760 }, Qt.Asynchronous)
            const done = () => { if (inc.object) { root.walk(inc.object, "", out, src); inc.object.destroy() } Qt.callLater(next) }
            if (inc.status !== Component.Loading) done()
            else inc.onStatusChanged = st => { if (st !== Component.Loading) done() }
        }
        next()
    }
    // abrir um resultado de fora (launcher): abre a janela e vai ate o cartao
    property var pendingOpen: null
    function show(r) { pendingOpen = r; Settings.settingsOpen = true }

    // ---- conteudo da janela (o mesmo na camada do shell e na janela normal do Hyprland) ----
    Component {
        id: bodyC
    Rectangle {
        id: body
        objectName: "settingsBody"   // dialogos das paginas (ex.: recorte da imagem do terminal) abrem por cima da janela toda
        anchors.fill: parent
        radius: root.windowed ? 0 : 22
        color: Theme.gl(Theme.bg, 1)   // so aparece nos cantos; o fundo da coluna de conteudo tem piso de opacidade
        clip: true
        focus: true
        // ---- busca e abrir um resultado (iguais nas duas formas de janela) ----
        Connections { target: root; function onSearchFor(q) { search.text = q; root.buildIndex() } }
        Connections { target: root; function onFindFor(q) { body.pendingFind = q; search.text = q; root.buildIndex(); body.tryFind() } }
        property string pendingFind: ""
        // a janela flutuante e reaproveitada: ao reabrir, sem a busca e no topo da pagina (como uma janela nova)
        Connections { target: root; function onOpenChanged() { if (root.open && root.windowed) { search.text = ""; pageFlick.contentY = 0 } } }
        function takePending() { if (root.pendingOpen) { const r = root.pendingOpen; root.pendingOpen = null; Qt.callLater(() => body.open(r)) } }
        Component.onCompleted: { takePending(); takeReveal() }
        Connections { target: root; function onPendingOpenChanged() { body.takePending() } }
        function tryFind() { if (pendingFind === "" || root.indexing || !root.index.length) return; const r = root.results; pendingFind = ""; if (r.length) open(r[0]) }
        Connections { target: root; function onIndexingChanged() { if (!root.indexing) body.tryFind() } }
        // outra pagina pediu para rolar ate um cartao (Settings.settingsReveal)
        function takeReveal() { if (Settings.settingsReveal === "") return; revealT.card = Settings.settingsReveal; revealT.label = ""; revealT.interval = 160; revealT.restart(); Settings.settingsReveal = "" }
        Connections { target: Settings; function onSettingsRevealChanged() { body.takeReveal() } }
        // abre um resultado: vai para a pagina (e sub-pagina), rola ate a linha (abre o expansor dela) e acende
        function open(r) {
            const pageChanged = root.curId !== r.page || (r.sub && Settings.settingsSub !== r.sub)
            search.text = ""
            body.forceActiveFocus()
            if (r.sub) Settings.settingsSub = r.sub
            Settings.settingsPage = r.page
            revealT.card = r.card
            revealT.label = r.label ?? ""
            revealT.interval = pageChanged ? 140 : 30
            revealT.restart()
        }
        Timer {
            id: revealT
            property string card: ""
            property string label: ""
            onTriggered: {
                if (pageLoader.status !== Loader.Ready) { interval = 60; restart(); return }   // pagina ainda sendo criada (assincrona)
                const page = pageLoader.item
                let sec = null, row = null
                const kids = o => (o.item ? [o.item] : []).concat(Array.from(o.children ?? []))
                const findSec = o => { if (sec || !o) return; if (o.title === card && o.subtitle !== undefined) { sec = o; return } for (const ch of kids(o)) findSec(ch) }
                findSec(page)
                if (!sec) return
                if (typeof sec.tabKey === "string" && page.tab !== undefined) page.tab = sec.tabKey   // pagina com abas: vai para a aba da secao
                if (label !== "") {
                    const findRow = o => { if (row || !o) return; if (o.label === label && o.pulse) { row = o; return } for (const ch of kids(o)) findRow(ch) }
                    findRow(sec)
                }
                const target = row ?? sec
                // abre os expansores no caminho ate a linha
                for (let p = target.parent; p && p !== page; p = p.parent) if (p.expander === true) p.open = true
                Qt.callLater(() => {
                    const y = target.mapToItem(page, 0, 0).y
                    pageFlick.contentY = Math.max(0, Math.min(Math.max(0, pageFlick.contentHeight - pageFlick.height), y - (content.kit && jumps.visible ? 76 : 24)))
                    if (target.pulse) target.pulse()
                })
            }
        }
        Keys.onEscapePressed: { if (root.query !== "") { root.query = ""; search.text = "" } else Settings.settingsOpen = false }
        // teclado: Ctrl+F busca; Tab / Shift+Tab (ou Ctrl+PageDown / PageUp) trocam de pagina; setas e PageUp/PageDown rolam
        function focusSearch() {
            if (body.narrow) body.peek = true
            else body.collapsePref = false
            search.forceActiveFocus()
        }
        function stepPage(d) {
            const ids = root.allPages.map(p => p.id)
            const i = Math.max(0, ids.indexOf(root.curId))
            Settings.settingsPage = ids[(i + d + ids.length) % ids.length]
        }
        function scrollBy(dy) { const f = pageFlick; f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY + dy)) }
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier
            if (ctrl && e.key === Qt.Key_F) { body.focusSearch(); e.accepted = true }
            else if (e.key === Qt.Key_Tab || (ctrl && e.key === Qt.Key_PageDown)) { stepPage(1); e.accepted = true }
            else if (e.key === Qt.Key_Backtab || (ctrl && e.key === Qt.Key_PageUp)) { stepPage(-1); e.accepted = true }
            else if (e.key === Qt.Key_Down) { scrollBy(90); e.accepted = true }
            else if (e.key === Qt.Key_Up) { scrollBy(-90); e.accepted = true }
            else if (e.key === Qt.Key_PageDown) { scrollBy(pageFlick.height * 0.85); e.accepted = true }
            else if (e.key === Qt.Key_PageUp) { scrollBy(-pageFlick.height * 0.85); e.accepted = true }
        }

        // contorno desenhado por cima de tudo (senao a barra lateral cobre a borda)
        // borda de vidro por cima de tudo (a mesma luz da moldura); na janela do Hyprland segue o arredondamento dele
        // (na janela do Hyprland nao: o canto e recortado por ele e o fio nunca casa com a curva = serrilhado; a borda dele contorna)
        GlassRim { anchors.fill: parent; z: 100; visible: !root.windowed && strength > 0.01; radius: 22 }

        // ---- barra lateral: icone + nome; em janela estreita recolhe para so os icones (o botao do topo abre por cima) ----
        readonly property bool narrow: width < 1000
        property bool collapsePref: false
        property bool peek: false
        property bool resetAsk: false
        readonly property bool collapsed: narrow ? !peek : collapsePref
        onNarrowChanged: peek = false
        Item {
            id: side
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: body.collapsed ? 68 : 248
            Behavior on width { NumberAnimation { duration: SetK.base; easing.type: Easing.BezierSpline; easing.bezierCurve: SetK.ease } }
            clip: true
            z: 5
            readonly property real inner: width - 24
            // um unico retangulo com cantos arredondados so na esquerda (o da direita fica cortado): o vidro nao dobra
            Rectangle { x: 0; y: 0; width: parent.width + 40; height: parent.height; radius: root.windowed ? 0 : 22; color: Theme.gl(Theme.sidebar, 1) }
            Rectangle { visible: !Settings.glass; anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.border; opacity: 0.6 }
            // divisoria no vidro: o fio de luz do vidro fosco, fraco, com cintilos longos espalhados (os mesmos do Arquivos)
            ShaderEffect {
                visible: Settings.glass
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: Math.max(1, Math.ceil(Theme.glintT))   // o fio e 1 px; o cintilo ocupa a espessura escolhida para dentro
                readonly property real len: height
                readonly property real wid: width
                readonly property real glintT: Theme.glintT
                readonly property color col: Theme.frostRim
                readonly property vector4d glint: Theme.glint
                fragmentShader: Qt.resolvedUrl("../shaders/line.frag.qsb")
            }

            Column {
                id: sideTop
                x: 12; y: 8
                width: side.inner
                spacing: 4
                // recolher / abrir a barra lateral + busca (recolhida: so a lupa, que abre a barra e foca o campo)
                Row {
                    width: parent.width; height: 36
                    spacing: 6
                    Rectangle {
                        width: body.collapsed ? parent.width : 36; height: 36; radius: 10
                        color: colM.containsMouse ? Theme.cardHi : "transparent"
                        UiIcon { anchors.centerIn: parent; name: body.collapsed ? "menu" : "menuOpen"; size: 19; color: Theme.muted }
                        MouseArea {
                            id: colM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { if (body.narrow) body.peek = !body.peek; else body.collapsePref = !body.collapsePref }
                            onContainsMouseChanged: { if (!tip) return; if (containsMouse && body.collapsed) tip.request("Menu", 8 + (36 - tip.height) / 2); else tip.release("Menu") }
                        }
                    }
                    UiField {
                        id: search
                        visible: !body.collapsed
                        width: parent.width - 42; height: 36
                        placeholderText: "Buscar opção  (Ctrl+F)"
                        leftPadding: 32
                        onTextChanged: root.query = text
                        onActiveFocusChanged: if (activeFocus) root.buildIndex()
                        Keys.onEscapePressed: { text = ""; body.forceActiveFocus() }
                        Keys.onReturnPressed: if (root.results.length) body.open(root.results[0])
                        UiIcon { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: "search"; size: 15; color: Theme.muted }
                    }
                }
                Rectangle {
                    visible: body.collapsed
                    width: parent.width; height: 36; radius: 10
                    color: sM.containsMouse ? Theme.cardHi : Theme.track
                    border.width: 0
                    UiIcon { anchors.centerIn: parent; name: "search"; size: 16; color: Theme.muted }
                    MouseArea { id: sM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: body.focusSearch() }
                }
                // cabecalho: foto e nome; o clique leva a Conta e Sobre. Aberta, as duas ferramentas ficam no canto dele
                Item {
                    id: profHdr
                    width: parent.width; height: 40
                    Rectangle { anchors.fill: parent; radius: 12; color: prM.pressed ? Theme.card : (prM.containsMouse ? Theme.cardHi : "transparent")
                        scale: prM.pressed ? 0.98 : 1
                        Behavior on scale { enabled: root.open; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                    Row {
                        x: body.collapsed ? (parent.width - 36) / 2 : 4
                        spacing: 10
                        anchors.verticalCenter: parent.verticalCenter
                        Avatar { size: 32; ring: 2 }
                        Column {
                            visible: !body.collapsed
                            anchors.verticalCenter: parent.verticalCenter
                            UiText { text: Profile.name; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; width: side.inner - 34 - 10 - 4 - 70; elide: Text.ElideRight }
                            UiText { text: Profile.desc || "Configurações"; color: Theme.muted; font.pixelSize: 12; width: side.inner - 34 - 10 - 4 - 70; elide: Text.ElideRight }
                        }
                    }
                    MouseArea { id: prM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { body.peek = false; Settings.settingsPage = "account" } }
                    // so com a janela aberta: a flutuante fica viva escondida (veja keepWin) e nao deve medir nada parada
                    property bool usingSys: false
                    function syncSys() { if (root.open && !usingSys) { usingSys = true; SysInfo.use() } else if (!root.open && usingSys) { usingSys = false; SysInfo.release() } }
                    Connections { target: root; function onOpenChanged() { prM.parent.syncSys() } }
                    Component.onCompleted: syncSys()
                    Component.onDestruction: if (usingSys) SysInfo.release()
                }
            }
            // lista das paginas: rola quando nao cabe (ao passar o mouse por cima, a roda rola)
            Flickable {
                id: navFlick
                anchors { left: parent.left; right: parent.right; top: sideTop.bottom; bottom: parent.bottom; leftMargin: 12; rightMargin: 12; topMargin: 2; bottomMargin: body.collapsed ? 80 : 2 }
                contentHeight: navCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                // pontas esmaecidas no proprio conteudo (shaders/fadeedge.frag): so do lado onde ainda ha mais paginas
                property real topF: contentY > 2 ? 1 : 0
                property real botF: fadeBot.more ? 1 : 0
                Behavior on topF { NumberAnimation { duration: SetK.fast } }
                Behavior on botF { NumberAnimation { duration: SetK.fast } }
                layer.enabled: topF > 0.001 || botF > 0.001
                layer.effect: ShaderEffect {
                    readonly property real topF: navFlick.topF
                    readonly property real botF: navFlick.botF
                    readonly property real len: navFlick.height
                    readonly property real fadePx: 32
                    fragmentShader: Qt.resolvedUrl("../shaders/fadeedge.frag.qsb")
                }
                // destaque da pagina atual: um so, desliza ate ela e estica no caminho (o mesmo gesto das abas do Inicio)
                Rectangle {
                    id: navSel
                    property real target: 0
                    property real a: 0
                    property real b: 38
                    property bool down: false
                    property bool ready: false
                    onTargetChanged: { if (!ready) { a = target; b = target + 38; ready = true; return } down = target > a; a = target; b = target + 38 }
                    readonly property var lead: [0.2, 0.9, 0.3, 1, 1, 1]
                    readonly property var trail: [0.6, 0, 0.25, 1, 1, 1]
                    Behavior on a { enabled: navSel.ready && root.open; NumberAnimation { duration: navSel.down ? 280 : 150; easing.type: Easing.BezierSpline; easing.bezierCurve: navSel.down ? navSel.trail : navSel.lead } }
                    Behavior on b { enabled: navSel.ready && root.open; NumberAnimation { duration: navSel.down ? 150 : 280; easing.type: Easing.BezierSpline; easing.bezierCurve: navSel.down ? navSel.lead : navSel.trail } }
                    visible: root.query === ""
                    x: 0; y: a; width: navCol.width; height: b - a; radius: 11
                    color: Theme.tint(0.18)
                }
                Column {
                    id: navCol
                    width: navFlick.width
                    spacing: 2
                Repeater {
                    model: root.groups
                    delegate: Column {
                        id: grp
                        required property var modelData
                        required property int index
                        width: parent.width
                        spacing: 2
                        Item {
                            width: parent.width; height: body.collapsed ? (grp.index === 0 ? 4 : 14) : (grp.index === 0 ? 34 : 36)
                            UiText {
                                visible: !body.collapsed
                                anchors { left: parent.left; leftMargin: 12; bottom: parent.bottom; bottomMargin: 6 }
                                text: grp.modelData.label; color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold
                            }
                            Rectangle { visible: body.collapsed && grp.index > 0; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 } height: 1; color: Theme.border }
                        }
                        Repeater {
                            model: grp.modelData.pages
                            delegate: Rectangle {
                                id: nav
                                required property var modelData
                                readonly property bool on: root.query === "" && root.curId === modelData.id
                                // posicao na coluna (para o destaque) e quanto o destaque cobre este item agora
                                readonly property real ny: { navCol.height; grp.y; return nav.mapToItem(navCol, 0, 0).y }
                                readonly property real cover: Math.max(0, Math.min(1, (Math.min(navSel.b, ny + 38) - Math.max(navSel.a, ny)) / 38))
                                onOnChanged: if (on) navSel.target = ny
                                onNyChanged: if (on) navSel.target = ny
                                Component.onCompleted: if (on) navSel.target = ny
                                width: grp.width; height: 38; radius: 11
                                color: !on && navMouse.containsMouse ? Theme.fill : "transparent"
                                Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 120 } }
                                scale: navMouse.pressed ? 0.97 : 1
                                Behavior on scale { enabled: root.open; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                UiIcon {
                                    id: navIc
                                    x: body.collapsed ? (parent.width - width) / 2 : 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    name: nav.modelData.icon; size: 18
                                    color: Qt.tint(Theme.muted, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, nav.cover))   // acende quando o destaque chega
                                }
                                UiText {
                                    visible: !body.collapsed
                                    anchors { left: navIc.right; leftMargin: 12; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    text: nav.modelData.label
                                    color: Qt.tint(Theme.muted, Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, nav.cover))
                                    font.pixelSize: 14; font.weight: Font.Medium   // peso fixo: trocar o peso alargava o texto e cortava o fim
                                }
                                MouseArea {
                                    id: navMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { search.text = ""; body.peek = false; Settings.settingsPage = nav.modelData.id }
                                    onContainsMouseChanged: {
                                        if (!tip) return; if (containsMouse && body.collapsed) tip.request(nav.modelData.label, nav.mapToItem(body, 0, 0).y + (nav.height - tip.height) / 2)
                                        else tip.release(nav.modelData.label)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            }

            // "mais" discreto embaixo quando ainda ha paginas (o esmaecimento das pontas e o layer.effect do navFlick)
            Item {
                id: fadeBot
                readonly property bool more: navFlick.contentY < navFlick.contentHeight - navFlick.height - 2
                anchors { left: navFlick.left; right: navFlick.right; bottom: navFlick.bottom }
                height: 32; z: 3
                opacity: more ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: SetK.fast } }
                UiIcon { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } name: "chevDown"; size: 16; color: Theme.muted }
            }
            // ferramentas: arquivo de configuracao (clique abre, direito copia o caminho) e restaurar (abre a confirmacao).
            // Abertas ficam no canto do cabecalho; recolhidas, empilhadas no pe da barra
            Grid {
                id: tools
                columns: body.collapsed ? 1 : 2
                spacing: 2
                z: 4
                x: body.collapsed ? 12 + (side.inner - width) / 2 : 12 + side.inner - width - 4
                y: body.collapsed ? side.height - height - 8 : sideTop.y + profHdr.y + (profHdr.height - height) / 2
                UiButton {
                    id: cfgBtn
                    property bool copied: false
                    width: 32; height: 32
                    icon: copied ? "check" : "pencil"
                    kind: "ghost"
                    onClicked: Qt.openUrlExternally(Qt.resolvedUrl("../settings.json"))
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.RightButton; hoverEnabled: true
                        onClicked: { Quickshell.clipboardText = Quickshell.shellPath("settings.json"); cfgBtn.copied = true; cfgT.restart() }
                        onContainsMouseChanged: { const t = cfgBtn.copied ? "Caminho copiado" : "Abrir settings.json (botão direito copia o caminho)"; if (containsMouse) tip.request(t, cfgBtn.mapToItem(body, 0, 0).y + (32 - tip.height) / 2); else tip.release(t) }
                    }
                    Timer { id: cfgT; interval: 1500; onTriggered: cfgBtn.copied = false }
                }
                UiButton {
                    id: resetBtn
                    width: 32; height: 32
                    icon: "restore"
                    kind: body.resetAsk ? "danger" : "ghost"
                    onClicked: body.resetAsk = !body.resetAsk
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.NoButton; hoverEnabled: true
                        onContainsMouseChanged: { const t = "Restaurar padrão"; if (containsMouse) tip.request(t, resetBtn.mapToItem(body, 0, 0).y + (32 - tip.height) / 2); else tip.release(t) }
                    }
                }
            }
        }
        // confirmacao de "Restaurar padrao": diz o que muda e o que fica
        Rectangle {
            id: resetCard
            visible: opacity > 0
            opacity: body.resetAsk ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: SetK.fast } }
            z: 60
            x: side.width + 10
            y: Math.max(10, Math.min(body.height - height - 10, tools.mapToItem(body, 0, 0).y - 8))
            width: 300; height: rcCol.implicitHeight + 28; radius: 14
            color: Theme.cardHi; border.width: 1; border.color: Theme.border   // flutua: contorno
            MouseArea { anchors.fill: parent }
            Column {
                id: rcCol
                x: 14; y: 14; width: parent.width - 28
                spacing: 6
                UiText { width: parent.width; text: "Restaurar o padrão do shell?"; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                UiText { width: parent.width; wrapMode: Text.WordWrap; color: Theme.muted; font.pixelSize: 12
                    text: "Barras, tema, animações, painéis, wallpaper, bloqueio e energia voltam ao padrão. Seus widgets da área de trabalho, visuais salvos e atalhos continuam." }
                Item { width: 1; height: 4 }
                Row {
                    spacing: 8
                    UiButton { text: "Cancelar"; onClicked: body.resetAsk = false }
                    UiButton { text: "Restaurar padrão"; kind: "danger"; onClicked: { body.resetAsk = false; Settings.reset() } }
                }
            }
        }
        // dica com o nome da pagina (barra lateral recolhida)
        Rectangle {
            id: tip
            property string text: ""
            property real lastHide: 0          // ms do ultimo fechamento: vizinhos logo depois abrem sem atraso
            property string wantText: ""
            property real wantY: 0
            function request(t, yy) {
                wantText = t; wantY = yy
                if (text !== "" || Date.now() - lastHide < 600) { delayT.stop(); text = t; y = yy }
                else delayT.restart()
            }
            function release(t) {
                if (wantText === t) { delayT.stop(); wantText = "" }
                if (text === t) { text = ""; lastHide = Date.now() }
            }
            Timer { id: delayT; interval: 450; onTriggered: { tip.text = tip.wantText; tip.y = tip.wantY } }
            visible: text !== ""
            z: 50
            x: side.width + 6
            width: tipT.implicitWidth + 20; height: 28; radius: 8
            color: Theme.cardHi
            border.width: 1; border.color: Theme.border
            UiText { id: tipT; anchors.centerIn: parent; text: tip.text; color: Theme.text; font.pixelSize: 12; font.weight: Font.Medium }
        }

        // ---- conteudo: coluna centralizada (largura maxima da pagina; as do kit usam 760) ----
        Item {
            id: content
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            readonly property bool kit: !!(pageLoader.item && pageLoader.item.kitPage) && root.query === ""
            readonly property real colW: Math.min(kit ? SetK.maxWidth : 900, width - 72)
            readonly property real colX: Math.max(36, (width - colW) / 2)
            // fundo da coluna de conteudo: segue o Vidro, mas nunca abaixo de 0.86 (texto de outra janela nao atravessa os rotulos)
            Rectangle { anchors.fill: parent; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Math.max(0.86, Theme.gl(Theme.bg, 1).a)) }

            // em janela com a barra do sistema (modo tradicional), fechar fica so nela
            UiButton { id: closeBtn; z: 10; visible: !(root.windowed && HyprSync.sysBars); anchors { right: parent.right; top: parent.top; margins: 14 } icon: "close"; kind: "ghost"; onClicked: Settings.settingsOpen = false }

            // cabecalho das paginas antigas e da busca (as do kit trazem o proprio titulo)
            Item {
                id: header
                visible: !content.kit
                x: content.colX
                y: 24
                width: content.colW
                // o lugar das pilulas fica reservado desde a entrada da pagina (elas sao montadas um instante depois e empurravam
                // tudo para baixo); jumpSeen lembra quais paginas nao tem pilulas, para essas so ajustar na primeira visita
                property var jumpSeen: ({})
                readonly property bool reserveJumps: root.query === "" && (jumps.cards.length >= 3 || (jumpSeen[root.curId] ?? true))
                height: visible ? 50 + (reserveJumps ? 44 : 0) : 0
                Column {
                    anchors { left: parent.left; right: parent.right; rightMargin: 40; top: parent.top }
                    spacing: 3
                    UiText { text: root.query !== "" ? "Busca" : root.cur.label; color: Theme.text; font.family: Theme.fontTitle; font.pixelSize: SetK.fPage; font.weight: Font.Bold }
                    UiText {
                        text: root.query === "" ? root.cur.desc : (root.indexing && !root.index.length ? "Montando o índice…" : root.results.length + (root.results.length === 1 ? " resultado" : " resultados") + " para “" + root.query + "”")
                        color: Theme.muted; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width
                    }
                }
                Timer {
                    id: jumpT
                    interval: 60
                    property int pass: 0   // so a segunda passada (pagina ja montada) pode dizer que a pagina nao tem pilulas
                    onTriggered: {
                        const out = [], page = pageLoader.item
                        if (!page || pageLoader.status !== Loader.Ready) { jumps.cards = []; restart(); return }
                        pass++
                        const find = o => { if (!o) return; if (typeof o.title === "string" && o.title !== "" && o.subtitle !== undefined && o.visible) { if (!out.some(e => e.item === o)) out.push({ title: o.title, icon: o.icon ?? "", item: o }); return } for (const ch of (o.item ? [o.item] : []).concat(Array.from(o.children ?? []))) find(ch) }
                        if (page.kitPage) for (const ch of Array.from(page.children)) find(ch)   // a propria pagina tambem tem title/subtitle
                        else find(page)
                        jumps.cards = out
                        jumps.contentX = 0
                        const has = out.length >= 3
                        if ((has || pass >= 2) && (header.jumpSeen[root.curId] ?? true) !== has) { const js = Object.assign({}, header.jumpSeen); js[root.curId] = has; header.jumpSeen = js }
                        if (!has && pass < 2) { interval = 350; restart() } else interval = 60
                        // pagina do kit: o lugar das pilulas ja vem reservado; so some quando a pagina pronta confirma que nao tem
                        if (page.kitPage) { const hn = out.length >= 3 || (pass < 2 && (header.jumpSeen[root.curId] ?? true)); if (page.hasNav !== hn) page.hasNav = hn }
                        jumps.spy()
                    }
                }
            }

            Flickable {
                id: pageFlick
                Connections { target: root; function onScrollTo(y) { pageFlick.contentY = Math.max(0, Math.min(pageFlick.contentHeight - pageFlick.height, y)) } }
                anchors { left: parent.left; right: parent.right; top: header.visible ? header.bottom : parent.top; bottom: parent.bottom; topMargin: header.visible ? 18 : 0 }
                contentHeight: pageLoader.implicitHeight + (content.kit ? 56 : 28)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: false   // so a roda do mouse rola (arrastar nao)
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    acceptedModifiers: Qt.NoModifier
                    onWheel: e => { const f = pageFlick; f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY - e.angleDelta.y)) }
                }
                Loader {
                    id: pageLoader
                    x: content.colX
                    y: content.kit ? 28 : 0
                    width: content.colW
                    sourceComponent: root.comps[root.curId] ?? startC
                    active: root.open || !root.windowed   // a janela flutuante fica viva escondida; a pagina nao (nada dela roda parado)
                    // criada aos poucos entre os quadros: a pagina Tema e cores sozinha travava ~110 ms (abrir e trocar de pagina)
                    asynchronous: true
                    visible: root.query === ""
                    onSourceComponentChanged: { jumps.cards = []; pageFlick.contentY = 0; jumpT.pass = 0; jumpT.interval = 60; jumpT.restart() }
                    onLoaded: { pageIn.restart(); jumpT.restart() }   // a entrada so quando a pagina existe (ela e criada aos poucos)
                    // troca de pagina: entra subindo um pouco e aparecendo (curto: e navegacao frequente)
                    property real shift: 0
                    transform: Translate { y: pageLoader.shift }
                    ParallelAnimation {
                        id: pageIn
                        NumberAnimation { target: pageLoader; property: "opacity"; from: 0.4; to: 1; duration: 160; easing.type: Easing.OutCubic }
                        NumberAnimation { target: pageLoader; property: "shift"; from: 8; to: 0; duration: 180; easing.type: Easing.OutCubic }
                    }
                }
            }
            // barra de rolagem (so com a pagina maior que a janela). O trilho nao encosta nas pontas: comeca abaixo das
            // pilulas grudadas e para antes do canto arredondado; o pegador anda so dentro dele (antes, com a altura minima,
            // passava do fim). Fica mais visivel ao rolar, engrossa sob o mouse e pode ser arrastado ou clicado no trilho.
            Item {
                id: sbar
                readonly property real maxY: Math.max(0, pageFlick.contentHeight - pageFlick.height)
                readonly property real trackY: Math.max(64, pageFlick.y + 8)   // fixo: abaixo do X e da faixa de pilulas grudada (58 px)
                readonly property real th: Math.max(40, height * pageFlick.height / Math.max(1, pageFlick.contentHeight))
                visible: maxY > 1 && root.query === ""
                z: 8
                anchors.right: parent.right
                y: trackY; width: 18; height: Math.max(0, parent.height - 20 - trackY)
                property bool awake: false
                Timer { id: sleepT; interval: 900; onTriggered: sbar.awake = false }
                Connections { target: pageFlick; function onContentYChanged() { sbar.awake = true; sleepT.restart() } }
                MouseArea {
                    id: sbm
                    anchors.fill: parent
                    hoverEnabled: true
                    property real grab: 0
                    function move(my) { pageFlick.contentY = Math.max(0, Math.min(sbar.maxY, (my - grab) / Math.max(1, sbar.height - sbar.th) * sbar.maxY)) }
                    onPressed: m => { const inThumb = m.y >= thumb.y && m.y <= thumb.y + thumb.height; grab = inThumb ? m.y - thumb.y : thumb.height / 2; if (!inThumb) move(m.y) }
                    onPositionChanged: m => { if (pressed) move(m.y) }
                    onWheel: e => pageFlick.contentY = Math.max(0, Math.min(sbar.maxY, pageFlick.contentY - e.angleDelta.y))
                }
                Rectangle {
                    id: thumb
                    readonly property bool wide: sbm.containsMouse || sbm.pressed
                    anchors.right: parent.right; anchors.rightMargin: 5
                    width: wide ? 8 : 4; radius: width / 2
                    height: sbar.th
                    y: Math.round((sbar.height - sbar.th) * (sbar.maxY > 0 ? pageFlick.contentY / sbar.maxY : 0))
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, sbm.pressed ? 0.5 : wide ? 0.4 : sbar.awake ? 0.3 : 0.16)
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Behavior on color { enabled: sbar.visible; ColorAnimation { duration: 180 } }
                }
            }
            // "Nesta pagina": um atalho para cada secao (rola ate ela e acende a borda); marca a secao que esta na tela.
            // Paginas do kit: nasce sob o titulo e gruda no topo quando a pagina rola. Paginas antigas: fica no cabecalho fixo.
            Rectangle {
                visible: jumps.stuck
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: jumps.y + jumps.height + 12
                z: 6
                color: Theme.bg
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.border; opacity: 0.55 }
            }
            Flickable {
                id: jumps
                property var cards: []
                property int active: 0
                readonly property real homeY: content.kit ? pageLoader.y + ((pageLoader.item && pageLoader.item.navY) || 0) - pageFlick.contentY : header.y + header.height - height
                readonly property bool stuck: visible && content.kit && homeY < 14
                visible: root.query === "" && cards.length >= 3
                opacity: visible ? 1 : 0   // entram com um fade curto no lugar ja reservado
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                x: content.colX
                y: content.kit ? Math.max(14, homeY) : homeY
                z: 7
                width: content.colW - (stuck ? 30 : 0)
                height: 32
                contentWidth: jumpRow.implicitWidth
                clip: true
                interactive: false
                Behavior on contentX { enabled: root.open; NumberAnimation { duration: SetK.base; easing.type: Easing.OutCubic } }
                // secao atual: a ultima cujo topo ja passou da faixa (no fim da pagina, a ultima)
                function spy() {
                    const page = pageLoader.item
                    if (!page || !cards.length) { active = 0; return }
                    let a = 0
                    if (pageFlick.contentY >= pageFlick.contentHeight - pageFlick.height - 2 && pageFlick.contentY > 0) a = cards.length - 1
                    else for (let i = 0; i < cards.length; i++) { const it = cards[i].item; if (it && it.mapToItem && it.mapToItem(page, 0, 0).y - 110 <= pageFlick.contentY) a = i }
                    active = a
                }
                onActiveChanged: {   // mantem o atalho da secao atual a vista
                    const ch = jumpRow.children[active]
                    if (!ch || contentWidth <= width) return
                    if (ch.x < contentX) contentX = Math.max(0, ch.x - 24)
                    else if (ch.x + ch.width > contentX + width) contentX = Math.min(contentWidth - width, ch.x + ch.width - width + 24)
                }
                Connections { target: pageFlick; function onContentYChanged() { jumps.spy() } }
                Connections { target: Settings; function onSettingsSubChanged() { jumps.cards = []; jumpT.restart() } }
                Connections { target: pageLoader.item; ignoreUnknownSignals: true; function onTabChanged() { jumps.cards = []; pageFlick.contentY = 0; jumpT.restart() } }
                WheelHandler { onWheel: e => { const f = jumps; f.contentX = Math.max(0, Math.min(Math.max(0, f.contentWidth - f.width), f.contentX - e.angleDelta.y - e.angleDelta.x)) } }
                Row {
                    id: jumpRow
                    spacing: 6
                    Repeater {
                        model: jumps.cards
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool on: index === jumps.active
                            height: 30; width: jr.implicitWidth + 22; radius: 15
                            scale: jm.pressed ? 0.97 : 1
                            Behavior on scale { enabled: root.open; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            color: on ? Theme.tint(0.22) : jm.containsMouse ? Theme.fillHi : Theme.fill   // tom, sem contorno
                            border.width: 0
                            Behavior on color { enabled: root.open && (targetProperty.object?.visible ?? false); ColorAnimation { duration: SetK.fast } }
                            Row {
                                id: jr
                                anchors.centerIn: parent
                                spacing: 6
                                UiIcon { visible: !!modelData.icon; name: modelData.icon; size: 13; color: on ? Theme.accent : Theme.muted; anchors.verticalCenter: parent.verticalCenter }
                                UiText { text: modelData.title; color: on ? Theme.text : Theme.muted; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea { id: jm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { revealT.card = modelData.title; revealT.label = ""; revealT.interval = 10; revealT.restart() } }
                        }
                    }
                }
            }
            // ---- resultados da busca ----
            Flickable {
                id: resFlick
                visible: root.query !== ""
                x: content.colX
                width: content.colW
                anchors { top: header.bottom; bottom: parent.bottom; topMargin: 18; bottomMargin: 14 }
                contentHeight: resCol.implicitHeight
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                WheelHandler { onWheel: e => { const f = resFlick; f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY - e.angleDelta.y)) } }
                Connections { target: root; function onQueryChanged() { resFlick.contentY = 0 } }
            Column {
                id: resCol
                width: resFlick.width
                spacing: 6
                UiText { visible: root.results.length === 0 && root.index.length > 0; text: "Nada encontrado para “" + root.query + "”. Tente outra palavra (ex.: blur, mola, relógio, bloqueio)."; color: Theme.muted; font.pixelSize: 13 }
                Repeater {
                    model: root.results
                    delegate: Rectangle {
                        id: rr
                        required property var modelData
                        required property int index
                        width: parent.width; height: 54; radius: 12
                        color: index === 0 ? Theme.tint(0.16) : rrm.containsMouse ? Theme.fillHi : Theme.fill   // primeiro resultado (Enter) com a tinta do acento
                        border.width: 0
                        Item {
                            id: rrIc
                            x: 14; anchors.verticalCenter: parent.verticalCenter
                            width: 20; height: 20
                            UiIcon { anchors.centerIn: parent; name: (root.pageInfo(rr.modelData.page) ?? {}).icon ?? "cog"; size: 18; color: Theme.muted }
                        }
                        Column {
                            anchors { left: rrIc.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            UiText { width: parent.width; elide: Text.ElideRight; text: rr.modelData.label || rr.modelData.card; color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                            UiText { width: parent.width; elide: Text.ElideRight; text: rr.modelData.pageLabel + "  ›  " + rr.modelData.card + (rr.modelData.desc ? "  ·  " + rr.modelData.desc : ""); color: Theme.muted; font.pixelSize: 11 }
                        }
                        MouseArea { id: rrm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: body.open(rr.modelData) }
                    }
                }
            }
            }

        }
    }
    }

    // ---- janela normal do Hyprland (padrao): os paineis do shell abrem por cima dela; nada desvia nem some ----
    // janela flutuante: criada na primeira abertura e so escondida ao fechar (recriar a janela e o corpo travava a interface
    // ~120 ms a cada abertura; viva custa ~15 MB). A pagina descarrega ao fechar e a busca e a rolagem voltam ao comeco
    property bool keepWin: false
    LazyLoader {
        active: root.windowed && (root.open || root.keepWin)

        FloatingWindow {
            id: fw
            title: "Configurações do shell"
            implicitWidth: 1160
            implicitHeight: 800
            minimumSize: Qt.size(820, 560)
            color: "transparent"
            Component.onCompleted: root.keepWin = true
            Connections { target: root; function onOpenChanged() { fw.visible = root.open } }
            onClosed: Settings.settingsOpen = false
            Loader { anchors.fill: parent; sourceComponent: bodyC; focus: true }
            FadeLayer { target: fw.contentItem }   // troca de tema sem tranco (ThemeFade)
        }
    }

    LazyLoader {
        active: root.alive && !root.windowed

        PanelWindow {

            screen: Quickshell.screens[0]   // tela principal: a moldura que abre este painel fica nela (sem isso nasceria na tela em foco)
            id: win
            // tela inteira e transparente (so a janela de verdade recebe o mouse): assim ela pode deslizar sem o compositor redimensionar nada
            anchors { left: true; right: true; top: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: win.away || !root.open ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand
            WlrLayershell.namespace: "mine-settings"
            // area que pega o mouse: um item proprio, sem transformacoes e sempre o mesmo (o Region nao acompanha
            // deslocamentos por transform nem troca de item direito; quando ficava desatualizado os cliques atravessavam a janela)
            mask: Region { item: hit }
            FadeLayer { target: win.contentItem }   // troca de tema sem tranco (ThemeFade)
            Item {
                id: hit
                readonly property bool on: !win.away && root.open
                x: on ? body.x : 0; y: on ? body.y : 0
                width: on ? body.width : 0; height: on ? body.height : 0
            }

            // ---- entrada/saida: animacao "Janela de configuracoes" (pagina Animacoes); por padrao a mesma das camadas do Hyprland
            // (slide 500 ms emphasizedDecel / 400 ms emphasizedAccel). O fade usa a curva padrao, com o tempo da animacao.
            // (o Hyprland nao anima esta janela: regra no_anim gerada pelo HyprSync)
            property real sp: 0   // deslize: 0 = uma tela inteira acima, 1 = no lugar
            property real fp: 0   // opacidade
            Component.onCompleted: { contentItem.opacity = Qt.binding(() => Math.min(1, win.fp)); inAnim.start() }
            Connections {
                target: root
                function onOpenChanged() { if (root.open) { outAnim.stop(); inAnim.start() } else { inAnim.stop(); outAnim.start() } }
            }
            ParallelAnimation {
                id: inAnim
                MotionAnim { target: win; property: "sp"; to: 1; use: "settings" }
                NumberAnimation { target: win; property: "fp"; to: 1; duration: Math.max(1, Motion.durationOf("settings", false)); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
            }
            ParallelAnimation {
                id: outAnim
                MotionAnim { target: win; property: "sp"; to: 0; use: "settings"; out: true }
                NumberAnimation { target: win; property: "fp"; to: 0; duration: Math.max(1, Motion.durationOf("settings", true)); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                onFinished: root.alive = false
            }

            readonly property real bw: Math.min(1160, width - 60)
            readonly property real bh: Math.min(800, height - 90)
            readonly property real cx0: (width - bw) / 2
            readonly property real cy0: (height - bh) / 2
            readonly property var place: {
                const m = 16
                if (!root.panelOpen) return { ok: true, x: cx0, y: cy0 }
                if (!root.busy) return { ok: false, x: cx0, y: cy0 }   // flutuante ou ainda esperando outro painel recolher
                const R = root.busy.rect, sd = root.busy.side
                if (cx0 + bw <= R.x - m || R.x + R.w + m <= cx0 || cy0 + bh <= R.y - m || R.y + R.h + m <= cy0) return { ok: true, x: cx0, y: cy0 }
                if (sd === "bottom") { const y = Math.min(cy0, R.y - m - bh); return { ok: y >= m, x: cx0, y: y } }
                if (sd === "top") { const y = Math.max(cy0, R.y + R.h + m); return { ok: y + bh <= height - m, x: cx0, y: y } }
                if (sd === "left") { const x = Math.max(cx0, R.x + R.w + m); return { ok: x + bw <= width - m, x: x, y: cy0 } }
                const x = Math.min(cx0, R.x - m - bw); return { ok: x >= m, x: x, y: cy0 }
            }
            readonly property bool away: !place.ok

            // conteudo: posicao, desvio dos paineis acoplados e animacao de entrada/saida ficam aqui
            Loader {
                id: body
                sourceComponent: bodyC
                focus: true
                transform: Translate { y: -win.height * (1 - win.sp) }
                x: win.away ? win.cx0 : win.place.x
                y: win.away ? win.cy0 : win.place.y
                width: win.bw; height: win.bh
                // so anima o desvio dos paineis: ao abrir a janela ja nasce no lugar (senao viria do canto, na diagonal)
                property bool settled: false
                Timer { interval: 120; running: win.width > 0; onTriggered: body.settled = true }
                Behavior on x { enabled: body.settled; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: body.settled; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                opacity: win.away ? 0 : 1
                scale: win.away ? 0.96 : 1
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            }

        }
    }
}
