//@ pragma UseQApplication
// Seu Quickshell: uma moldura fina na tela com barras que "sobem" (engrossam) onde voce quiser.
//   - UMA janela de tela cheia desenha tudo num so Shape (sem sobreposicao: o vidro/blur fica uniforme)
//   - ela e "click-through"; o espaco e reservado por janelinhas transparentes
//   - cada barra tem uma janela propria (BarWindow) com os modulos
//   - tudo vem de Settings (settings.json); a geometria, de Geometry.qml
// Recarregue com: mine-shell restart
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import qs.bar
import qs.config
import qs.desktop
import qs.frame
import qs.home
import qs.left
import qs.panels
import qs.services
import qs.settings
import qs.terminal
import qs.tools
import qs.ui
import qs.wallpaper

ShellRoot {
    id: shell
    // sem recarregar sozinho ao salvar um .qml: com UseQApplication, desmontar as janelas no recarregamento as vezes
    // aborta no Qt (QWindow::unsetCursor) e pode deixar o shell parado. Para aplicar mudancas: mine-shell restart
    settings.watchFiles: false

    // a moldura e as barras ficam sempre na tela principal (a primeira); sem isso o Hyprland escolhe a tela em foco na hora de criar a janela
    // e, com o foco na tela do Wacom, a moldura nascia la e a principal ficava sem barra
    readonly property var mainScreen: Quickshell.screens[0]
    readonly property color baseColor: Settings.barColor
    readonly property color fillColor: Qt.rgba(baseColor.r, baseColor.g, baseColor.b, Settings.glass ? Settings.glassOpacityEff / 100 : 1)

    Component.onCompleted: { HyprSync.ready; AppThemes.ready; Idle.ready; Terminal.id; TermPrompt.on; TermFetch.on }

    // Super+Q (qs-close-or-kill): fecha o que estiver aberto do shell; responde false se nao havia nada (ai fecha a janela do app)
    IpcHandler {
        target: "panels"
        function closeall(): bool {
            const any = Settings.settingsOpen || Settings.launcherOpen || Settings.wpPickerOpen || Settings.homeOpen || Settings.leftOpen
                || Power.menuOpen || Profile.picking || Profile.editing !== ""
            Settings.settingsOpen = false; Settings.launcherOpen = false; Settings.wpPickerOpen = false; Settings.homeOpen = false; Settings.leftOpen = false
            Power.menuOpen = false
            if (Profile.picking || Profile.editing !== "") Profile.cancel()
            return any
        }
        // diagnostico: estado e progresso (0..1) de cada painel
        function status(): string {
            return JSON.stringify({ launcher: [Settings.launcherOpen, BarState.launcherProg], home: [Settings.homeOpen, BarState.homeProg],
                picker: [Settings.wpPickerOpen, BarState.pickerProg], notif: [BarState.notifCount, BarState.notifProg], osd: [Osd.showing, BarState.osdProg],
                settings: Settings.settingsOpen, composition: Settings.composition,
                geo: { launcher: shell.geo.launcher ? shell.geo.launcher.rect : null, home: shell.geo.home ? shell.geo.home.rect : null, osd: shell.geo.osd ? shell.geo.osd.rect : null } })
        }
        // diagnostico: ler / mudar uma configuracao (valor em JSON) e ver onde cada barra ficou
        function get(key: string): string { return JSON.stringify(Settings[key]) }
        function set(key: string, json: string): string {
            try { Settings[key] = JSON.parse(json); return JSON.stringify(Settings[key]) } catch (e) { return "erro: " + e }
        }
        function barset(i: int, key: string, json: string): string {
            try { const v = JSON.parse(json); Settings.mutate(b => { b[i][key] = v }); return JSON.stringify(Settings.bars[i][key]) } catch (e) { return "erro: " + e }
        }
        // so funcoes sem argumentos (uma chamada sem o indice ja apagou a barra errada)
        // modulos de teste numa secao de uma barra (a pagina Barras faz o mesmo pela interface)
        function addmod(bar: int, sec: int, type: string): string { Settings.addModule(bar, sec, type); return JSON.stringify(Settings.bars[bar].sections[sec].modules.map(m => m.type)) }
        function rmmod(bar: int, sec: int, idx: int): string { Settings.removeModule(bar, sec, idx); return JSON.stringify(Settings.bars[bar].sections[sec].modules.map(m => m.type)) }
        function setmod(bar: int, sec: int, idx: int, key: string, json: string): string {
            try { Settings.setModuleOpt(bar, sec, idx, key, JSON.parse(json)); return JSON.stringify(Settings.bars[bar].sections[sec].modules[idx]) } catch (e) { return "erro: " + e }
        }
        function setsec(bar: int, sec: int, key: string, json: string): string {
            try { Settings.setSection(bar, sec, key, JSON.parse(json)); return JSON.stringify(Settings.bars[bar].sections[sec][key]) } catch (e) { return "erro: " + e }
        }
        function rmbar(i: int): string { if (i < 0 || i >= Settings.bars.length) return "erro: indice"; Settings.removeBar(i); return String(Settings.bars.length) }
        function call(fn: string): string {
            const f = Settings[fn]
            if (typeof f !== "function") return "erro: " + fn + " nao existe"
            if (f.length > 0) return "erro: " + fn + " precisa de argumentos"
            try { const r = f(); return r === undefined ? "ok" : JSON.stringify(r) } catch (e) { return "erro: " + e }
        }
        // diagnostico: mostra uma dica de texto como se o mouse estivesse na barra de cima (tip <texto> | tip off)
        function tip(text: string): string {
            if (text === "off") { BarState.pop = null; return "ok" }
            BarState.tipEnter(text.replace(/_/g, " "), "top", { x: 900, y: 0, w: 30, h: 34 })
            BarState.pop = BarState.popPending
            return "ok"
        }
        // diagnostico: abre um cartao de detalhes da barra de cima (calendar | resources | updates | ...) ou fecha (off)
        function popup(kind: string): string {
            BarState.pop = kind === "off" ? null : { kind: kind, opts: ({}), side: "top", type: kind, rect: { x: 900, y: 0, w: 30, h: 34 } }
            return "ok"
        }
        function color(id: string): string { return "theme " + Theme.role(id) + " · paleta " + ThemeColors.of(id) + " · t " + ThemeColors.t[id] + " · fam " + JSON.stringify(Theme.family(id)) }
        function bars(): string {
            return JSON.stringify((shell.geo.bars || []).map((b, i) => b ? { i: i, side: b.side, hidden: !!b.hidden, det: !!b.detached, full: !!b.full, t: b.t, rect: b.rect } : null))
        }
    }   // carrega o HyprSync (singleton) ja no inicio

    // mostrar / esconder todas as barras: qs -c mine ipc call bar toggle | open | close | status
    IpcHandler {
        target: "bar"
        function toggle(): string { BarState.barsOpen = !BarState.barsOpen; return BarState.barsOpen ? "aberta" : "fechada" }
        function open(): string { BarState.barsOpen = true; return "aberta" }
        function close(): string { BarState.barsOpen = false; return "fechada" }
        // Super segurado: revela as barras escondidas e mostra numeros nos workspaces
        function superdown(): string { BarState.superSet(true); return "segurado" }
        function superup(): string { BarState.superSet(false); return "solto" }
        function status(): string { return BarState.barsOpen ? "aberta" : "fechada" }
        // teste dos cartoes abertos por clique: bar popdemo modstyle|traymenu|wsicons|close (usa a primeira barra, no meio da tela)
        function popdemo(kind: string): string {
            if (kind === "close") { BarState.pop = null; return "ok" }
            const rect = { x: 600, y: 900, w: 30, h: 30 }
            if (kind === "modstyle") BarState.pop = { kind: "modstyle", side: "bottom", type: "clock", bar: 0, sec: 0, mod: 0, opts: ({}), rect: rect }
            else if (kind === "traymenu") { const t = SystemTray.items.values.find(i => i.hasMenu); if (!t) return "sem icone com menu"; BarState.pop = { kind: "traymenu", menu: t.menu, side: "bottom", opts: ({}), rect: rect } }
            else return "?"
            BarState.popKeep()
            return "ok"
        }
    }

    // diagnostico de fluidez: qs -c mine ipc call diag bench 4000 (mede os quadros por 4 s) ; depois diag report
    IpcHandler {
        target: "diag"
        // sonda da troca de tema sem tranco: troca primaria <-> terciaria pelo ThemeFade (chamar de novo desfaz)
        function fadetest(): string {
            const t = ThemeColors.t
            if (!t || t.primary === undefined) return "sem paleta"
            const n = Object.assign({}, t, { primary: t.tertiary, tertiary: t.primary, primaryContainer: t.tertiaryContainer, tertiaryContainer: t.primaryContainer,
                onPrimaryContainer: t.onTertiaryContainer, onTertiaryContainer: t.onPrimaryContainer, onPrimary: t.onTertiary, onTertiary: t.onPrimary })
            ThemeFade.run(() => ThemeColors.t = n)
            return "ok " + ThemeFade.layers.filter(l => l.canFade).length + " janelas"
        }
        function bars(): string { return HyprConf.barsLive(0) + " | carregado=" + HyprSync.barsLoaded + " msg=" + HyprSync.barsMsg }   // cores da barra das janelas tradicionais
        function looks(): string { return JSON.stringify(Looks.snapshot(["windows"])) }   // o que o grupo Janelas de um visual guardaria agora
        // janelas como o Quickshell as ve (a dock so lista as que tem classe no lastIpcObject)
        function wins(): string {
            return Hyprland.toplevels.values.map(t => (t.address ?? "?") + " cls=" + (t.lastIpcObject ? t.lastIpcObject.class : "-") + " app=" + (t.wayland ? t.wayland.appId : "-")
                + " ws=" + (t.workspace ? t.workspace.name : "-")).join("\n")
        }
        // previa das janelas de um app como a do dock (lado esquerdo, perto do topo); "fechar" fecha
        function winpop(cls: string): string {
            if (cls === "fechar") { BarState.pop = null; return "ok" }
            const ws = Hyprland.toplevels.values.filter(t => ((t.lastIpcObject && t.lastIpcObject.class) || (t.wayland && t.wayland.appId) || "") === cls)
            BarState.popEnter({ kind: "windows", bar: 0, side: "left", wins: ws, title: cls, rect: { x: 8, y: 130, w: 34, h: 34 } })
            return "" + ws.length
        }
        function bench(ms: int): string { benchFA.times = []; benchT.interval = Math.max(200, ms); benchT.restart(); benchFA.running = true; return "ok" }
        function report(): string {
            const t = benchFA.times.map(x => Math.round(x * 1000)), s = t.slice().sort((a, b) => a - b)
            return JSON.stringify({ n: t.length, max: s[s.length - 1] ?? 0, p95: s[Math.floor(s.length * 0.95)] ?? 0, over20: t.filter(x => x > 20).length,
                slow: t.map((x, i) => x > 20 ? i + ":" + x : "").filter(x => x !== "").slice(0, 30).join(" "), sys: SysInfo.cost })
        }
    }
    Timer { id: benchT; onTriggered: benchFA.running = false }

    WallpaperWindow {}
    Switcher {}
    WallpaperPicker { geo: shell.geo }
    SettingsWindow { id: settingsWin; geo: shell.geo }
    AppsWindow {}
    Launcher { geo: shell.geo; settingsRef: settingsWin }
    Notifications { geo: shell.geo }
    OsdWindow { geo: shell.geo }
    BarPopup {}
    RegionSelector {}
    RecFrame {}
    GameOverlay {}
    OnScreenKeyboard {}
    ScreenTranslator {}
    // servicos que precisam existir desde o inicio (singletons so nascem quando alguem os usa)
    readonly property var services: [HotCorners.actions.length, Battery.present, Brightness.available, NightLight.active, SystemGuard.updates, DropShelf.files.length]
    Home { geo: shell.geo }
    Left { geo: shell.geo }
    PowerMenu {}
    PhotoEditor {}
    PickWindow {}
    PolkitWindow {}
    Overview {}
    LockScreen {}
    DesktopLayer { geo: shell.geo }

    PanelWindow {
        id: frame
        screen: shell.mainScreen
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // paineis acoplados vivem aqui dentro (FrameHost): mouse so onde um painel aberto pede, teclado conforme o painel
        mask: Region { regions: FrameHost.regions }
        WlrLayershell.keyboardFocus: FrameHost.focusMode === 2 ? WlrKeyboardFocus.Exclusive : FrameHost.focusMode === 1 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace: "mine-frame"   // a regra de blur do Hyprland casa com este nome

        readonly property var geo: Geometry.compute(width, height, BarState.p)

        FrameAnimation { id: benchFA; property var times: []; running: false; onTriggered: times.push(frameTime) }
        PaletteExtractor {}   // gera a paleta do tema a partir do wallpaper (so age com o tema ligado)

        // sombra das barras soltas (opcao "shadow"): fica por baixo do desenho da moldura
        Shape {
            anchors.fill: parent
            // sem barra com sombra: nao cria a camada nem o efeito (eram duas texturas de tela cheia compostas a cada quadro)
            visible: frame.geo.detShadow !== "M0 0"
            preferredRendererType: Shape.GeometryRenderer
            layer.enabled: visible
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.9; shadowVerticalOffset: 4; shadowScale: 1.0 }
            ShapePath {
                fillColor: "black"
                strokeColor: "transparent"
                PathSvg { path: frame.geo.detShadow }
            }
        }
        // moldura na GPU (padrao): uniao suave das formas num shader, antialias analitico
        FrameSdf {
            id: frameSdf
            anchors.fill: parent
            publish: true
            visible: Settings.frameSdf && fits
            geo: frame.geo
            fill: shell.fillColor
        }
        // desenho antigo (opcao desligada ou mais de 8 blocos)
        Shape {
            anchors.fill: parent
            visible: !frameSdf.visible
            // GeometryRenderer + camada em 2x: o CurveRenderer (mais leve) gera artefatos onde as formas se sobrepoem
            preferredRendererType: Shape.GeometryRenderer
            layer.enabled: visible   // suaviza as bordas (o GeometryRenderer nao tem antialias proprio)
            layer.samples: 4         // multisample na GPU: bordas lisas sem a textura de tela cheia em 2x (era 4x mais pixels por quadro)
            ShapePath {
                fillColor: shell.fillColor
                strokeColor: "transparent"
                fillRule: ShapePath.WindingFill
                PathSvg { path: frame.geo.path }
            }
        }
        // contorno fino das barras soltas (opcao "border")
        Shape {
            anchors.fill: parent
            visible: frame.geo.detBorder !== "M0 0"   // sem contorno: sem a camada em 2x
            preferredRendererType: Shape.GeometryRenderer
            layer.enabled: visible
            layer.samples: 4
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.border
                strokeWidth: 1
                PathSvg { path: frame.geo.detBorder }
            }
        }

        // grao proprio da moldura: textura de ruido recortada pelo formato da moldura (so aparece se shellGrain > 0)
        Item {   // mascara: o mesmo desenho, em branco
            id: grainMask
            anchors.fill: parent
            visible: false
            layer.enabled: Settings.shellGrain > 0   // sem grao: nao desenha a mascara (antes renderizava sempre)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.GeometryRenderer
                layer.enabled: Settings.shellGrain > 0
                layer.samples: 8
                ShapePath {
                    fillColor: "white"
                    strokeColor: "transparent"
                    fillRule: ShapePath.WindingFill
                    PathSvg { path: frame.geo.path }
                }
            }
        }
        Image {
            id: grainTex
            anchors.fill: parent
            visible: false
            source: Qt.resolvedUrl("noise.png")
            fillMode: Image.Tile
        }
        MultiEffect {
            anchors.fill: parent
            visible: Settings.shellGrain > 0
            source: grainTex
            maskEnabled: true
            maskSource: grainMask
            opacity: Settings.shellGrain / 100
        }
        // camada dos paineis acoplados (Inicio, painel esquerdo, seletor, avisos): acima do vidro, no mesmo quadro que ele
        Item { id: panelLayer; anchors.fill: parent; Component.onCompleted: FrameHost.layer = panelLayer }
        // relogio de quadro do shell (FrameClock): bate a cada quadro desta janela, no compasso da tela
        Binding { target: FrameClock; property: "win"; value: panelLayer.Window.window }
        // troca de tema sem tranco (ThemeFade): a moldura e os paineis acoplados se fundem nas cores novas
        FadeLayer { target: frame.contentItem }
        Binding { target: ThemeFade; property: "frameMoving"; value: frameSdf.moving }
    }

    readonly property var geo: frame.geo

    // faixa fina em todo o comprimento de cada lado que tem barra escondida: encostar nela revela a barra (opcao "Revelar encostando em qualquer ponto da borda")
    component EdgeReveal: PanelWindow {
        id: er
        screen: shell.mainScreen
        required property string side
        readonly property bool vert: side === "left" || side === "right"
        visible: Settings.barEdgeReveal && BarState.barsOpen && Settings.bars.some(b => b.side === side && b.autoHide)
        anchors {
            top: side !== "bottom"
            bottom: side !== "top"
            left: side !== "right"
            right: side !== "left"
        }
        implicitWidth: vert ? Math.max(1, Math.min(16, Settings.barHoverStrip)) : 1
        implicitHeight: vert ? 1 : Math.max(1, Math.min(16, Settings.barHoverStrip))
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "mine-edge"
        HoverHandler { onHoveredChanged: BarState.setEdge(er.side, hovered) }
    }
    EdgeReveal { side: "top" }
    EdgeReveal { side: "bottom" }
    EdgeReveal { side: "left" }
    EdgeReveal { side: "right" }

    Variants {
        model: Settings.bars.map((b, i) => i)
        delegate: BarWindow {
            screen: shell.mainScreen
            geo: shell.geo
        }
    }

    // ---- reservas de espaco: janelinhas transparentes que so empurram as janelas dos apps ----
    component Reserve: PanelWindow {
        screen: shell.mainScreen
        required property string side
        readonly property int zone: Math.round(shell.geo.zone[side] ?? 0)
        visible: zone > 0
        anchors {
            top: side !== "bottom"
            bottom: side !== "top"
            left: side !== "right"
            right: side !== "left"
        }
        implicitWidth: 1
        implicitHeight: 1
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: zone
        color: "transparent"
        mask: Region {}
    }

    // telas extras (ex.: a tela de uma mesa digitalizadora): a mesma moldura e as mesmas barras, sem os paineis
    Variants {
        model: Quickshell.screens.filter(sc => sc.name !== Quickshell.screens[0].name)
        delegate: ScreenChrome { required property var modelData; screenObj: modelData }
    }

    Reserve { side: "top" }
    Reserve { side: "bottom" }
    Reserve { side: "left" }
    Reserve { side: "right" }
}
