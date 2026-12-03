// Seletor de wallpaper: um painel sai da borda da tela (acoplado a moldura, ou flutuante) com as imagens enfileiradas.
// Role o mouse (ou use as setas, Home/End, R = aleatorio) para navegar; Enter, Espaco ou clique aplica; Esc fecha.
// Lado (cima/baixo/esquerda/direita), acoplado e deslocamento: Settings.wpPicker*  (pagina Wallpaper).
// IPC:  qs -c mine ipc call wallpaper pick | next | prev | random
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Effects
import qs.bar
import qs.config
import qs.frame
import qs.services
import qs.ui

Scope {
    id: root
    property var geo: ({ picker: null })   // resultado de Geometry.compute (vem do shell.qml)
    property string src: "local"           // fonte do seletor: local (pasta) | wh (Wallhaven)

    IpcHandler {
        target: "wallpaper"
        function pick(): void { if (!Settings.wpPickerOpen && Settings.wpSystemDialog) { Pick.image("Escolha o wallpaper", p => Wallpaper.set(p)); return }
            if (!Settings.wpPickerOpen) { Settings.launcherOpen = false; Settings.homeOpen = false; Settings.leftOpen = false } Settings.wpPickerOpen = !Settings.wpPickerOpen }
        function close(): void { Settings.wpPickerOpen = false }
        function next(): void { Wallpaper.step(1) }
        function prev(): void { Wallpaper.step(-1) }
        function random(): void { Wallpaper.random() }
        function peek(): void { Wallpaper.peek = !Wallpaper.peek }
    }

    // mantem a janela ate a animacao de saida terminar
    property bool alive: false
    property bool warm: false
    Timer { interval: 1500; running: true; onTriggered: { root.warm = true; warmOff.start() } }
    Timer { id: warmOff; interval: 12000; onTriggered: root.warm = false }
    Connections {
        target: Settings
        function onWpPickerOpenChanged() {
            if (Settings.wpPickerOpen) { closeTimer.stop(); root.alive = true }
            else closeTimer.restart()
        }
    }
    Timer { id: closeTimer; interval: Motion.durationOf("picker", true) + 80; onTriggered: { root.alive = false; root.src = "local" } }

    // a janela fica sempre carregada (so escondida quando fechada): as miniaturas continuam decodificadas na memoria
    LazyLoader {
        active: true

        // vive dentro da janela da moldura (FrameHost): vidro e conteudo no mesmo quadro (em janela propria os cards ficavam um
        // quadro atras do vidro e escorregavam dentro dele)
        Item {
            id: win
            parent: FrameHost.layer
            anchors.fill: parent
            visible: root.alive || root.warm   // 'warm': carrega as miniaturas ao iniciar
            readonly property var screen: Quickshell.screens[0]
            readonly property int focusMode: Settings.wpPickerOpen ? 2 : 0
            readonly property Region inputRegion: Settings.wpPickerOpen ? fullHit : null
            Region { id: fullHit; item: win }
            Component.onCompleted: FrameHost.add(win)
            Component.onDestruction: FrameHost.remove(win)
            // portao: o painel so comeca a andar um quadro depois de ficar visivel (o primeiro quadro com o conteudo a mostra e o mais
            // caro e, dentro da moldura, caia no meio do movimento: um quadro perdido no comeco da abertura)
            property int warmTicks: 0
            onVisibleChanged: { if (visible) { warmTicks = 2; FrameClock.kick() } else BarState.pickerGate = false }
            Connections { target: FrameClock; enabled: win.warmTicks > 0; function onTick() { if (--win.warmTicks <= 0) BarState.pickerGate = true; else FrameClock.kick() } }
            readonly property real fw: screen ? screen.width : width
            readonly property real fh: screen ? screen.height : height

            // ---- geometria ----
            readonly property string side: Settings.wpPickerSide
            readonly property bool vert: side === "left" || side === "right"
            readonly property bool docked: Settings.wpPickerDocked
            readonly property real e: Settings.edge                       // espessura da moldura
            readonly property real cellLen: vert ? 142 : 256              // tamanho de um item ao longo da fila
            readonly property real contentDepth: Geometry.pickerDepth(vert)   // profundidade do conteudo
            readonly property real len: Geometry.pickerLen(vert, fw, fh)
            readonly property real total: vert ? fh : fw
            readonly property bool gridMode: Settings.wpLayout === "grid"
            readonly property var items: root.src === "wh" ? Wallhaven.results : Wallpaper.entries
            function focusView() { if (!Settings.wpPickerOpen) return; if (gridMode) gv.forceActiveFocus(); else list.forceActiveFocus() }
            readonly property int detailMs: Math.min(Motion.durationOf("picker", false), Math.round(150 / Motion.speed))
            readonly property int selectedIndex: gridMode ? gv.currentIndex : list.currentIndex
            readonly property var selected: selectedIndex >= 0 && selectedIndex < items.length ? items[selectedIndex] : null
            readonly property real pp: BarState.pickerProg                // progresso (0..1), mesma animacao das barras

            // acoplado: a moldura (Geometry) ja cresceu ate aqui; usamos o retangulo dessa "barra"
            readonly property var pk: geo.picker
            // flutuante: posicao propria
            readonly property real fcenter: Math.max(len / 2 + 20, Math.min(total - len / 2 - 20, total / 2 + Settings.wpPickerOffset))
            readonly property real v0: e + Settings.wpPickerGap
            readonly property rect fbox: side === "top" ? Qt.rect(fcenter - len / 2, v0, len, contentDepth)
                : side === "bottom" ? Qt.rect(fcenter - len / 2, fh - v0 - contentDepth, len, contentDepth)
                : side === "left" ? Qt.rect(v0, fcenter - len / 2, contentDepth, len)
                : Qt.rect(fw - v0 - contentDepth, fcenter - len / 2, contentDepth, len)

            // retangulo do conteudo (tela)
            readonly property rect box: docked && pk ? (
                side === "top" ? Qt.rect(pk.rect.x, pk.rect.y + e + 8, pk.rect.w, contentDepth)
                : side === "bottom" ? Qt.rect(pk.rect.x, pk.rect.y + 12, pk.rect.w, contentDepth)
                : side === "left" ? Qt.rect(pk.rect.x + e + 8, pk.rect.y, contentDepth, pk.rect.h)
                : Qt.rect(pk.rect.x + 12, pk.rect.y, contentDepth, pk.rect.h)) : fbox

            // docked: parte visivel do painel (cresce da borda) -> recorta o conteudo; ele tambem sobe junto
            readonly property real fullDepth: docked && pk ? pk.t : 0
            // + a ponta do vidro elastico (BarState.panelTip): o conteudo vai junto quando o vidro passa do lugar e volta com ele
            readonly property real vis: docked ? Math.max(0, e + (fullDepth - e) * pp) + (pk && pp > 0.01 ? BarState.panelTip : 0) : 0
            readonly property rect clipR: !docked || !pk ? Qt.rect(0, 0, 0, 0)
                : side === "top" ? Qt.rect(pk.rect.x, 0, pk.rect.w, vis)
                : side === "bottom" ? Qt.rect(pk.rect.x, fh - vis, pk.rect.w, vis)
                : side === "left" ? Qt.rect(0, pk.rect.y, vis, pk.rect.h)
                : Qt.rect(fw - vis, pk.rect.y, vis, pk.rect.h)
            // quanto o conteudo ainda esta deslocado em direcao a borda
            readonly property real lag: docked ? fullDepth - vis : (1 - pp) * (e + Settings.wpPickerGap + contentDepth + 40)

            // clique fora fecha
            MouseArea { anchors.fill: parent; onClicked: Settings.wpPickerOpen = false }
            // soltar uma imagem (ou video) vinda do gerenciador de arquivos: vira o wallpaper
            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: d => {
                    if (!d.hasUrls) return
                    const p = decodeURIComponent(d.urls[0].toString().replace(/^file:\/\//, ""))
                    if (/\.(png|jpe?g|webp|bmp|mp4|webm|mkv|mov|m4v)$/i.test(p)) { Wallpaper.set(p); d.acceptProposedAction() }
                }
            }

            // ---- flutuante: painel proprio que desliza da borda ----
            Rectangle {
                visible: !win.docked
                x: win.fbox.x - 8 + (win.side === "left" ? -win.lag : (win.side === "right" ? win.lag : 0))
                y: win.fbox.y - 8 + (win.side === "top" ? -win.lag : (win.side === "bottom" ? win.lag : 0))
                width: win.fbox.width + 16; height: win.fbox.height + 16
                radius: 24
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.94)
                border.width: 1; border.color: Theme.border
                MouseArea { anchors.fill: parent }
            }

            // ---- conteudo (recortado pela parte visivel do painel quando acoplado) ----
            Item {
                id: holder
                x: win.docked ? win.clipR.x : 0
                y: win.docked ? win.clipR.y : 0
                width: win.docked ? win.clipR.width : win.fw
                height: win.docked ? win.clipR.height : win.fh
                clip: win.docked

                MouseArea { anchors.fill: parent; visible: win.docked }   // clique no painel nao fecha

                Item {
                    id: inner
                    // coordenadas da tela: o conteudo fica no lugar final e sobe junto com a moldura
                    x: -holder.x + (win.side === "left" ? -win.lag : (win.side === "right" ? win.lag : 0))
                    y: -holder.y + (win.side === "top" ? -win.lag : (win.side === "bottom" ? win.lag : 0))
                    width: win.fw; height: win.fh
                    // A moldura, a grade e o carrossel compartilham o mesmo progresso, inclusive ao inverter o sentido.
                    readonly property real reveal: Math.max(0, Math.min(1, win.pp))
                    opacity: reveal * (2 - reveal)

                component PickerButton: UiButton {
                    required property string hint
                    width: tools.buttonSize
                    Accessible.name: hint
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: clicked()
                    HoverHandler { id: helpHover }
                    Controls.ToolTip.visible: Settings.wpPickerOpen && helpHover.hovered
                    Controls.ToolTip.delay: 550
                    Controls.ToolTip.text: hint
                }

                // ---- barra de ferramentas: fonte, pastas, ordem, tema, busca ----
                Row {
                    id: tools
                    x: win.box.x + Geometry.pickerPad; y: win.box.y + 4
                    width: win.box.width - 2 * Geometry.pickerPad
                    height: 34
                    spacing: compact ? 3 : 4
                    readonly property bool compact: width < 420
                    readonly property int buttonSize: compact ? 28 : 34
                    readonly property bool wh: root.src === "wh"
                    readonly property int nBtn: wh ? 5 : 6
                    UiField {
                        id: sfield
                        width: Math.min(360, Math.max(56, tools.width - tools.nBtn * (tools.buttonSize + tools.spacing) - 2 * tools.spacing))
                        leftPadding: width >= 125 ? 34 : 9
                        Accessible.name: tools.wh ? "Buscar no Wallhaven" : "Filtrar wallpapers"
                        UiIcon { visible: sfield.width >= 125; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: "search"; size: 16; color: Theme.muted }
                        placeholderText: width < 125 ? (tools.wh ? "Buscar" : "Filtrar") : (tools.wh ? "Buscar no Wallhaven…" : "Filtrar wallpapers  (/)")
                        text: tools.wh ? Wallhaven.query : Wallpaper.filter
                        onTextEdited: if (!tools.wh) Wallpaper.filter = text
                        onAccepted: { if (tools.wh) { Wallhaven.query = text; Wallhaven.newSearch() } win.focusView() }
                        Keys.onEscapePressed: { if (!tools.wh) { Wallpaper.filter = ""; text = "" } win.focusView() }
                    }
                    Item { width: Math.max(0, tools.width - sfield.width - tools.nBtn * (tools.buttonSize + tools.spacing) - tools.spacing); height: 1 }
                    PickerButton { hint: tools.wh ? "Ver arquivos locais" : "Buscar no Wallhaven"; icon: "web"; kind: "ghost"; checked: tools.wh; onClicked: root.src = tools.wh ? "local" : "wh" }
                    PickerButton { hint: win.gridMode ? "Usar carrossel" : "Usar grade"; icon: win.gridMode ? "view_column" : "view_grid"; kind: "ghost"; onClicked: Settings.wpLayout = win.gridMode ? "carousel" : "grid" }
                    PickerButton { hint: "Subir uma pasta"; visible: !tools.wh; icon: "arrowUp"; kind: "ghost"; onClicked: Wallpaper.up() }
                    PickerButton { hint: "Ir para a pasta de wallpapers"; visible: !tools.wh; icon: "folderHome"; kind: "ghost"; onClicked: Wallpaper.reset() }
                    PickerButton { hint: "Ordenação: " + ({"name":"nome","time":"data","size":"tamanho","manual":"manual"}[Settings.wpSort] ?? Settings.wpSort) + (Settings.wpSortRev ? " (inversa)" : "");
                        visible: !tools.wh; icon: Settings.wpSort === "name" ? "sortName" : (Settings.wpSort === "time" ? "sortTime" : (Settings.wpSort === "manual" ? "swap_horizontal" : "disk")); kind: "ghost"; checked: Settings.wpSortRev
                        onClicked: {
                            const o = ["name", "time", "size", "manual"]
                            if (!Settings.wpSortRev) Settings.wpSortRev = true
                            else { Settings.wpSortRev = false; Settings.wpSort = o[(o.indexOf(Settings.wpSort) + 1) % 4] }
                        }
                    }
                    PickerButton { hint: "Alterar ordenação da busca"; visible: tools.wh; icon: "sortName"; kind: "ghost"; onClicked: { Wallhaven.nextSort(); Wallhaven.newSearch() } }
                    PickerButton { hint: "Alternar tema claro ou escuro"; visible: !tools.wh; icon: Settings.themeModeEff === "dark" ? "night" : "sun"; kind: "ghost"; onClicked: Settings.themeMode = Settings.themeModeEff === "dark" ? "light" : "dark" }
                }

                // Todas as miniaturas do carrossel têm a mesma forma.
                Rectangle {
                    id: carouselMask
                    width: height * 16 / 9; height: list.thumbHeight
                    visible: false; radius: Settings.wpCardRadius; color: "white"
                    layer.enabled: !win.gridMode && list.count > 0
                    layer.smooth: true
                    layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                }

                // ---- fila de imagens ----
                PathView {
                    id: list
                    // a lista mostra exatamente N cartoes (a folga das margens fica fora dela: sem lasca do proximo wallpaper)
                    x: win.box.x + (win.vert ? 0 : Geometry.pickerPad); y: win.box.y + 40 + (win.vert ? Geometry.pickerPad : 0)
                    width: win.box.width - (win.vert ? 0 : 2 * Geometry.pickerPad); height: Math.max(1, caption.y - y - 3)
                    model: win.gridMode ? [] : win.items
                    visible: !win.gridMode
                    focus: !win.gridMode
                    clip: true
                    // carrossel circular: ao passar do ultimo volta ao primeiro (e vice-versa). Os itens correm por uma reta centrada
                    readonly property real span: (win.vert ? height : width)
                    pathItemCount: Math.min(list.count, Math.ceil(span / win.cellLen) + 2)
                    cacheItemCount: Math.min(8, Math.max(0, count - pathItemCount))
                    readonly property real thumbHeight: Math.max(1, Math.min(135, height - 8, (width - 8) * 9 / 16))
                    readonly property real runLen: pathItemCount * win.cellLen
                    path: Path {
                        startX: win.vert ? list.width / 2 : list.width / 2 - list.runLen / 2
                        startY: win.vert ? list.height / 2 - list.runLen / 2 : list.height / 2
                        PathLine {
                            x: win.vert ? list.width / 2 : list.width / 2 + list.runLen / 2
                            y: win.vert ? list.height / 2 + list.runLen / 2 : list.height / 2
                        }
                    }
                    // o PathView nao anima: pos (em cartoes, sem dar a volta) segue o alvo numa mola critica no relogio da moldura
                    // (FrameClock). Com a animacao dele, cada repeticao da tecla (35/s) virava um trecho curto fora do compasso da
                    // tela (60/s) e o carrossel andava aos trancos. Segurando a seta, anda a velocidade constante e freia no cartao seguinte
                    highlightRangeMode: PathView.NoHighlightRange
                    highlightMoveDuration: 0     // com duracao, ele anima o offset por conta propria e briga com a mola
                    interactive: false          // so a roda do mouse / setas movem
                    property real pos: 0
                    property real vel: 0        // cartoes por segundo
                    property real tgt: 0
                    property int cruise: 0      // segurando: -1 ou 1
                    property double cruiseT: 0
                    property double lastT: 0
                    property bool running: false
                    property bool own: false    // a troca de currentIndex veio da propria mola
                    readonly property real omega: 22   // um passo assenta em ~260 ms
                    function wrap(i) { const n = Math.max(1, count); return ((i % n) + n) % n }
                    function place() { offset = wrap(pathItemCount / 2 - pos) }
                    function setIndex(i) { own = true; currentIndex = wrap(i); own = false }
                    function snap() { cruise = 0; holdT.stop(); running = false; vel = 0; pos = tgt = currentIndex; place() }
                    function go(t) {
                        cruise = 0; holdT.stop(); tgt = t
                        if (win.detailMs < 50) { pos = t; vel = 0; place(); return }
                        if (!running) { running = true; lastT = Date.now() }
                        FrameClock.kick()
                    }
                    // alvo no equivalente mais perto (carrossel circular)
                    function seek(i) { const n = Math.max(1, count); let d = wrap(i - tgt); if (d > n / 2) d -= n; go(tgt + d) }
                    function tick() {
                        const now = FrameClock.now, dt = Math.min(0.05, Math.max(0, (now - lastT) / 1000))
                        lastT = now
                        if (cruise) {
                            // 9 -> 16 cartoes/s em 1,2 s segurando; a velocidade chega aos poucos (sem tranco no inicio)
                            const speed = cruise * (9 + 7 * Math.min(1, (now - cruiseT) / 1200))
                            vel += (speed - vel) * (1 - Math.exp(-dt * 12))
                            pos += vel * dt
                            tgt = Math.round(pos)
                            if (wrap(tgt) !== currentIndex) setIndex(tgt)
                        } else {
                            // solucao exata da mola critica para o passo dt (estavel com qualquer intervalo)
                            const w = omega, e = pos - tgt, c = vel + w * e, x = Math.exp(-w * dt)
                            pos = tgt + (e + c * dt) * x
                            vel = (c - w * (e + c * dt)) * x
                            if (Math.abs(pos - tgt) < 0.0005 && Math.abs(vel) < 0.01) { running = false; vel = 0; pos = tgt = wrap(tgt) }
                        }
                        place()
                        if (running) FrameClock.kick()
                    }
                    Connections { target: FrameClock; enabled: list.running; function onTick() { list.tick() } }
                    onPathItemCountChanged: place()
                    // Wallhaven: a lista cresce no fim (pagina seguinte); volta para onde estava em vez de pular para o comeco
                    property int whKeep: 0
                    onModelChanged: Qt.callLater(() => { if (root.src === "wh" && Wallhaven.appended) setIndex(whKeep); snap() })
                    function onOpen() { const i = Math.max(0, Wallpaper.entries.findIndex(f => f.path === Wallpaper.current)); setIndex(i); snap(); gv.currentIndex = i; gv.positionViewAtIndex(i, GridView.Center); win.focusView(); Qt.callLater(win.focusView); syncFocus() }
                    function syncFocus() { if (!Settings.wpPickerOpen) return; const ci = win.gridMode ? gv.currentIndex : currentIndex; const it = root.src === "local" && ci >= 0 && ci < win.items.length ? Wallpaper.entries[ci] : null; Wallpaper.pickerFocus = it && !it.dir ? it.path : "" }
                    Connections { target: Settings; function onWpLayoutChanged() { const i = win.gridMode ? list.currentIndex : gv.currentIndex; if (win.gridMode) gv.currentIndex = i; else list.currentIndex = i; Qt.callLater(win.focusView); Qt.callLater(list.syncFocus) } }
                    Connections {
                        target: root
                        function onAliveChanged() { if (root.alive) list.onOpen(); else Wallpaper.pickerFocus = "" }
                    }
                    Component.onCompleted: if (root.alive) onOpen()
                    // o PathView reposiciona sozinho ao trocar o indice: devolve na hora a posicao da mola (senao pula um quadro)
                    onCurrentIndexChanged: {
                        if (!own) seek(currentIndex); place(); if (Settings.wpPickerOpen) syncFocus()
                        if (root.src === "wh" && !win.gridMode) { whKeep = currentIndex; if (currentIndex >= count - 6) Wallhaven.loadMore() }
                    }
                    Component.onDestruction: Wallpaper.pickerFocus = ""

                    Keys.onEscapePressed: Settings.wpPickerOpen = false
                    Connections { target: Wallpaper; function onEntriesChanged() {
                        if (!root.alive || root.src !== "local") return
                        let i = 0
                        if (Wallpaper.reorderTo >= 0) { i = Wallpaper.reorderTo + Wallpaper.dirs.length; Wallpaper.reorderTo = -1 }
                        list.currentIndex = i; gv.currentIndex = i; list.syncFocus()
                    } }
                    Connections { target: root; function onSrcChanged() { list.currentIndex = 0; gv.currentIndex = 0; list.syncFocus() } }
                    // toque: um cartao (no maximo 3 a frente do que se ve). Repeticao da tecla: modo continuo ate soltar
                    function step(d, held) {
                        if (held && win.detailMs >= 50) {
                            if (cruise !== d) { cruise = d; cruiseT = Date.now(); if (!running) { running = true; lastT = Date.now() }; FrameClock.kick() }
                            holdT.restart()
                            return
                        }
                        const t = (cruise ? Math.round(pos) : tgt) + d
                        if (Math.abs(t - pos) > 3) return
                        go(t); setIndex(t)
                    }
                    // freia sem passar do ponto: a mola critica nao volta se o alvo esta a pelo menos vel/omega a frente
                    function release() {
                        if (!cruise) return
                        const d = cruise, ahead = pos + vel / omega
                        const t = d > 0 ? Math.ceil(ahead - 0.001) : Math.floor(ahead + 0.001)
                        go(t); setIndex(t)
                    }
                    Timer { id: holdT; interval: 140; onTriggered: list.release() }   // repeticao parou sem soltar (perdeu o foco)
                    Keys.onReleased: e => { if (!e.isAutoRepeat && (e.key === Qt.Key_Left || e.key === Qt.Key_Right || e.key === Qt.Key_Up || e.key === Qt.Key_Down)) list.release() }
                    // Alt+setas: move o wallpaper em foco (ordem manual)
                    function shift(d, e) { if (!(e.modifiers & Qt.AltModifier)) return false; const it = Wallpaper.entries[currentIndex]; if (it && !it.dir && Settings.wpSort === "manual") Wallpaper.moveFile(it.path, d); return true }
                    Keys.onLeftPressed: e => { if (!shift(-1, e)) step(-1, e.isAutoRepeat) }
                    Keys.onUpPressed: e => step(-1, e.isAutoRepeat)
                    Keys.onRightPressed: e => { if (!shift(1, e)) step(1, e.isAutoRepeat) }
                    Keys.onDownPressed: e => step(1, e.isAutoRepeat)
                    Keys.onReturnPressed: apply()
                    Keys.onEnterPressed: apply()
                    Keys.onSpacePressed: apply()
                    Keys.onPressed: e => {
                        if (e.key === Qt.Key_Home) currentIndex = 0
                        else if (e.key === Qt.Key_End) currentIndex = count - 1
                        else if (e.key === Qt.Key_Slash || e.key === Qt.Key_F) { sfield.forceActiveFocus(); sfield.selectAll() }
                        else if (e.key === Qt.Key_Backspace && root.src === "local") Wallpaper.up()
                        else if (e.key === Qt.Key_Delete && root.src === "local") { const it = Wallpaper.entries[currentIndex]; if (it && !it.dir) Wallpaper.delPath = it.path }
                        else if (e.key === Qt.Key_R && count > 1) {   // R: vai para um aleatorio (Enter aplica)
                            let n = currentIndex
                            while (n === currentIndex) n = Math.floor(Math.random() * count)
                            currentIndex = n
                        } else return
                        e.accepted = true
                    }
                    function apply() { if (currentIndex >= 0 && currentIndex < count) choose(root.src === "wh" ? Wallhaven.results[currentIndex] : Wallpaper.entries[currentIndex]) }
                    // dir: entra na pasta; Wallhaven: baixa e aplica; senao aplica (e fecha, se "fechar ao escolher")
                    function choose(it) {
                        if (!it) return
                        if (root.src === "wh") Wallhaven.take(it, true)
                        else if (it.dir) Wallpaper.enter(it.path)
                        else { Wallpaper.set(it.path); if (Settings.wpCloseAfter) Settings.wpPickerOpen = false }
                    }

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: e => list.step((e.angleDelta.y < 0 || e.angleDelta.x < 0) ? 1 : -1, false)
                    }

                    delegate: Item {
                        id: card
                        required property int index
                        required property var modelData
                        readonly property bool cur: PathView.isCurrentItem
                        // Um so movimento: o destaque acompanha o cartao enquanto ele passa pelo centro.
                        readonly property real emphasis: {
                            if (!PathView.onPath || win.detailMs < 50) return cur ? 1 : 0
                            const offset = win.vert ? y + (height - list.height) / 2 : x + (width - list.width) / 2
                            return Math.max(0, 1 - Math.abs(offset) / win.cellLen)
                        }
                        readonly property bool isDir: !!modelData.dir
                        readonly property bool isWh: root.src === "wh"
                        readonly property bool applied: !isWh && !isDir && modelData.path === Wallpaper.current
                        width: win.vert ? list.width : win.cellLen
                        height: win.vert ? win.cellLen : list.height
                        // entrada: os cartoes aparecem em cascata (do centro para fora) derivada do proprio progresso do painel: um so
                        // relogio (FrameClock, no compasso da tela) move vidro, painel e cartoes; com animacao propria (cronometro do Qt)
                        // eles escorregavam em relacao ao vidro. Aberto (pp = 1) todos ficam inteiros, seja qual for a selecao
                        readonly property real rise: {
                            if (win.pp >= 0.88 || win.gridMode) return 1
                            if (win.pp <= 0) return 0
                            const d = Math.abs(index - list.currentIndex)
                            const delay = Math.min(4, d, list.count - d) * 0.07
                            const t = 1 - Math.max(0, Math.min(1, (win.pp - delay) / 0.6))
                            return 1 - t * t * t
                        }
                        opacity: rise
                        Item {
                            id: tile
                            anchors.centerIn: parent
                            width: height * 16 / 9; height: list.thumbHeight
                            transform: [
                                Translate {
                                    readonly property real o: (1 - card.rise) * 10
                                    x: win.side === "left" ? -o : win.side === "right" ? o : 0
                                    y: win.side === "bottom" ? o : win.side === "top" ? -o : 0
                                }
                            ]
                            scale: Math.max(cm.containsMouse ? 0.99 : 0.975, 0.975 + 0.025 * card.emphasis)

                            KeyedImage {
                                id: thumb
                                contentKey: card.isDir ? "" : (card.isWh ? card.modelData.thumb : card.modelData.path)
                                anchors.fill: parent
                                source: card.isDir ? "" : (card.isWh ? card.modelData.thumb : Wallpaper.thumbUrl(card.modelData.path))
                                sourceSize: Qt.size(480, 270)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: false
                            }
                            Rectangle {   // pasta: cartao com icone
                                visible: card.isDir
                                anchors.fill: parent; radius: Settings.wpCardRadius; color: Theme.card
                                border.width: 1; border.color: Theme.border
                                UiIcon { anchors.centerIn: parent; anchors.verticalCenterOffset: -8; name: "folder"; size: 48; color: Theme.accent }
                            }
                            Rectangle {   // imagem vazia ou com erro: tile neutro do mesmo tamanho
                                visible: !card.isDir && !thumb.hasPixels
                                anchors.fill: parent; radius: Settings.wpCardRadius; color: Theme.track
                                UiIcon { anchors.centerIn: parent; name: "image"; size: 40; color: Theme.muted }
                            }
                            MultiEffect {
                                anchors.fill: parent
                                visible: !card.isDir && thumb.hasPixels
                                source: thumb
                                maskEnabled: true
                                maskSource: carouselMask
                                autoPaddingEnabled: false
                                opacity: cm.containsMouse ? 1 : 0.88 + 0.12 * card.emphasis
                            }
                            Rectangle {
                                anchors.fill: parent; anchors.margins: -3
                                radius: Settings.wpCardRadius + 3; color: "transparent"
                                border.width: 2; border.color: Theme.accent
                                opacity: card.emphasis
                            }
                            // marca do wallpaper aplicado
                            Rectangle {
                                visible: card.applied
                                anchors { right: parent.right; top: parent.top; margins: 7 }
                                width: 20; height: 20; radius: 10
                                color: Theme.accent
                                UiIcon { anchors.centerIn: parent; name: "check"; size: 13; color: Theme.accentText }
                            }
                            MouseArea {
                                id: cm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { list.currentIndex = card.index; list.choose(card.modelData) }
                            }
                            WpActions { anchors.fill: parent; visible: !card.isWh && !card.isDir; path: card.modelData.path || ""; shown: card.cur || cm.containsMouse; radius: Settings.wpCardRadius }
                        }
                    }
                }


                // ---- grade (Settings.wpLayout = grid): linhas fixas, rolagem pelo lado longo ----
                GridView {
                    id: gv
                    visible: win.gridMode
                    x: list.x; y: list.y; width: list.width; height: list.height
                    model: win.gridMode ? win.items : []
                    clip: true
                    flow: win.vert ? GridView.FlowLeftToRight : GridView.FlowTopToBottom
                    cellWidth: win.vert ? width / 2 : height / 2 * 16 / 9
                    cellHeight: win.vert ? width / 2 * 9 / 16 : height / 2
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: true
                    highlightMoveDuration: 120
                    onCurrentIndexChanged: {
                        if (Settings.wpPickerOpen && win.gridMode) list.syncFocus()
                        if (root.src === "wh" && win.gridMode) { list.whKeep = currentIndex; if (currentIndex >= count - 8) Wallhaven.loadMore() }
                    }
                    // rolando ate o fim da grade tambem pede mais; quando a lista cresce, mantem a selecao e a rolagem
                    onAtXEndChanged: if (atXEnd && root.src === "wh") Wallhaven.loadMore()
                    onAtYEndChanged: if (atYEnd && root.src === "wh") Wallhaven.loadMore()
                    property real keepX: 0
                    property real keepY: 0
                    onContentXChanged: if (count > 0) keepX = contentX
                    onContentYChanged: if (count > 0) keepY = contentY
                    onModelChanged: if (root.src === "wh" && Wallhaven.appended) Qt.callLater(() => { currentIndex = list.whKeep; contentX = keepX; contentY = keepY })
                    Keys.onEscapePressed: Settings.wpPickerOpen = false
                    Keys.onReturnPressed: list.choose(win.items[currentIndex])
                    Keys.onEnterPressed: list.choose(win.items[currentIndex])
                    Keys.onSpacePressed: list.choose(win.items[currentIndex])
                    Keys.onPressed: e => {
                        const it = win.items[currentIndex]
                        if ((e.modifiers & Qt.AltModifier) && (e.key === Qt.Key_Left || e.key === Qt.Key_Right || e.key === Qt.Key_Up || e.key === Qt.Key_Down)) {
                            if (it && !it.dir && root.src === "local" && Settings.wpSort === "manual") Wallpaper.moveFile(it.path, (e.key === Qt.Key_Left || e.key === Qt.Key_Up) ? -1 : 1)
                        }
                        else if (e.key === Qt.Key_Slash || e.key === Qt.Key_F) { sfield.forceActiveFocus(); sfield.selectAll() }
                        else if (e.key === Qt.Key_Backspace && root.src === "local") Wallpaper.up()
                        else if (e.key === Qt.Key_Delete && root.src === "local") { if (it && !it.dir) Wallpaper.delPath = it.path }
                        else if (e.key === Qt.Key_R && count > 1) currentIndex = Math.floor(Math.random() * count)
                        else return
                        e.accepted = true
                    }
                    WheelHandler {
                        enabled: !win.vert
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: e => { gv.contentX = Math.max(0, Math.min(Math.max(0, gv.contentWidth - gv.width), gv.contentX - (e.angleDelta.y + e.angleDelta.x) * 0.8)) }
                    }
                    delegate: Item {
                        id: gcell
                        required property int index
                        required property var modelData
                        readonly property bool cur: GridView.isCurrentItem
                        readonly property bool isDir: !!modelData.dir
                        readonly property bool isWh: root.src === "wh"
                        width: gv.cellWidth; height: gv.cellHeight
                        Item {
                            anchors.fill: parent; anchors.margins: 5
                            Rectangle {
                                visible: gcell.isDir
                                anchors.fill: parent; radius: Settings.wpCardRadius; color: Theme.card; border.width: 1; border.color: Theme.border
                                UiIcon { anchors.centerIn: parent; anchors.verticalCenterOffset: -6; name: "folder"; size: 36; color: Theme.accent }
                                UiText { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6 } horizontalAlignment: Text.AlignHCenter; text: gcell.modelData.name || ""; color: Theme.muted; font.pixelSize: 11; elide: Text.ElideRight }
                            }
                            RoundImage {
                                visible: !gcell.isDir
                                anchors.fill: parent; radius: Settings.wpCardRadius
                                contentKey: gcell.isDir ? "" : (gcell.isWh ? gcell.modelData.thumb : gcell.modelData.path)
                                source: gcell.isDir ? "" : (gcell.isWh ? gcell.modelData.thumb : Wallpaper.thumbUrl(gcell.modelData.path))
                                sourceSize: Qt.size(320, 180)
                                opacity: gcell.cur ? 1 : (gm.containsMouse ? 0.95 : 0.72)
                            }
                            Rectangle { anchors.fill: parent; radius: Settings.wpCardRadius; color: "transparent"; border.width: gcell.cur ? 2 : 0; border.color: Theme.accent }
                            Rectangle {
                                visible: !gcell.isWh && !gcell.isDir && gcell.modelData.path === Wallpaper.current
                                anchors { right: parent.right; top: parent.top; margins: 6 }
                                width: 18; height: 18; radius: 9; color: Theme.accent
                                UiIcon { anchors.centerIn: parent; name: "check"; size: 12; color: Theme.accentText }
                            }
                            MouseArea {
                                id: gm
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { gv.currentIndex = gcell.index; list.choose(gcell.modelData) }
                            }
                            WpActions { anchors.fill: parent; visible: !gcell.isWh && !gcell.isDir; path: gcell.modelData.path || ""; shown: gcell.cur || gm.containsMouse; radius: Settings.wpCardRadius }
                        }
                    }
                }

                Item {
                    id: caption
                    x: win.box.x + Geometry.pickerPad
                    y: win.box.y + win.box.height - height - 4
                    width: win.box.width - 2 * Geometry.pickerPad; height: 23
                    visible: win.selected !== null
                    UiText {
                        anchors { left: parent.left; right: ordinal.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: !win.selected ? "" : root.src === "wh" ? win.selected.res + (Wallhaven.downloading === win.selected.id ? " · Baixando…" : "")
                            : win.selected.dir ? win.selected.name : (win.selected.path || "").split("/").pop()
                        textFormat: Text.PlainText; elide: Text.ElideMiddle
                        color: Theme.text; font.pixelSize: 13; font.weight: Font.Medium
                    }
                    UiText {
                        id: ordinal
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: !win.selected ? "" : (win.selectedIndex + 1) + " / " + (root.src === "wh" ? Math.max(Wallhaven.total, win.items.length) + (Wallhaven.loading ? " · carregando…" : "") : win.items.length)
                        color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 }
                    }
                }

                UiText {
                    visible: win.items.length === 0
                    x: win.box.x; y: win.box.y + 40 + (win.box.height - 40) / 2 - height / 2; width: win.box.width
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.muted; font.pixelSize: 14; wrapMode: Text.Wrap; leftPadding: 24; rightPadding: 24
                    text: root.src === "wh" ? (Wallhaven.loading ? "Buscando…" : (Wallhaven.status || "Digite algo e Enter para buscar no Wallhaven")) : (Wallpaper.filter !== "" ? "Nada com esse nome. Limpe a busca para ver tudo." : "Nenhuma imagem em " + Wallpaper.viewDir + ". Escolha outra pasta ou adicione imagens nela.")
                }
                }
            }
        }
    }
}
