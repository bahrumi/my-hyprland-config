// Janela do Arquivos. Material hibrido: vidro na moldura (lateral + barra, a mesma opacidade da moldura do shell) e a
// area dos arquivos quase solida (94%), recortada com cantos concentricos aos da janela do Hyprland.
// A moldura e um retangulo de borda larga com o buraco do conteudo: o vidro nao fica por baixo do conteudo, entao os
// 94% valem contra o fundo de verdade (e nao 97,6% de duas camadas somadas).
import Quickshell
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "util.js" as U

FloatingWindow {
    id: win
    required property int wid
    required property string start
    signal gone
    signal spawn(string path)
    readonly property string tag: Quickshell.env("MINE_FILES_TAG") || ""
    title: (tag !== "" ? "[" + tag + "] " : "") + Places.title(path) + " — Arquivos"
    implicitWidth: 1120
    implicitHeight: 720
    minimumSize: Qt.size(640, 420)
    color: "transparent"
    visible: true
    onVisibleChanged: if (!visible) gone()

    // troca de tema sem tranco (Theme.swap); shaders/themefade.frag.qsb e copia do shell (o Quickshell nao le fora da pasta do app)
    FadeLayer { target: win.contentItem }

    // partes para as sondas de teste (shell.qml, IPC filesdev)
    readonly property var parts: ({ br: br, menu: menu, preview: preview, search: search, nameField: nameField, chooser: chooser, renamer: renamer, ask: ask, conflict: conflict, huePick: huePick, props: inspector.item })

    // ---------- modo e ordem (por janela; lembrados por pasta em Prefs) ----------
    property string viewMode: "grid"
    property string sortKey: "name"
    property bool rev: false
    function loadView(): void { const f = Prefs.forFolder(path); viewMode = f.view; sortKey = f.sort; rev = f.rev }
    function setView(v: string): void { viewMode = v; Prefs.remember(path, viewMode, sortKey, rev) }
    function setSort(k: string): void { if (sortKey === k) rev = !rev; else { sortKey = k; rev = false } Prefs.remember(path, viewMode, sortKey, rev) }
    function setRev(r: bool): void { rev = r; Prefs.remember(path, viewMode, sortKey, rev) }
    function openTerminal(dir: string): void { if (dir !== "" && dir !== "trash:") Helper.terminal(dir) }
    onPathChanged: if (path !== "") loadView()

    // ---------- navegacao ----------
    property string path: ""
    property var hist: []
    property var fut: []
    property int histRev: 0
    property string free: ""
    function go(p: string, fromHist: bool): void {
        if (p === "" || p === path) return
        const old = path
        if (!fromHist) { if (old !== "") hist.push(old); fut = [] }
        path = p
        histRev++
        search.text = ""
        br.deep = false
        br.forceActiveFocus()
        // subindo: seleciona a pasta de onde veio (Nautilus/Thunar)
        if (old.startsWith(p === "/" ? "/" : p + "/")) br.expect(p === "/" ? "/" + old.split("/")[1] : p + "/" + old.substring(p.length + 1).split("/")[0], false)
        free = ""
        if (p !== "trash:") Helper.req("fs", { path: p }, r => {
            if (win.path !== p) return
            if (r.error) {
                Helper.note("Não deu para abrir “" + p + "”: " + r.error, false, true)
                if (!fromHist) win.hist.pop()
                win.path = old !== "" ? old : Places.home
                win.histRev++
            }
            else win.free = U.size(r.free) + " livres"
        })
    }
    function back(): void { if (!hist.length) return; fut.push(path); histRev++; go(hist.pop(), true) }
    function forward(): void { if (!fut.length) return; hist.push(path); histRev++; go(fut.pop(), true) }
    function up(): void { if (path !== "/" && path !== "trash:") go(Helper.parent(path), false) }

    // ---------- abas (Nautilus, Dolphin): a vista e uma so; cada aba guarda pasta, historico, busca, selecao e rolagem ----------
    property var tabs: [{ path: "" }]   // a da vez fica desatualizada: o estado dela e o da janela
    property int cur: 0
    property int tabsRev: 0
    property int nextAside: -1          // abas do clique do meio entram em fila, depois da atual (Firefox)
    property var closed: []             // Ctrl+Shift+T reabre
    function snap(): var { return { path: path, hist: hist, fut: fut, sel: Object.keys(br.sel), y: br.view ? br.view.contentY : 0, q: search.text, deep: br.deep } }
    function enterTab(i: int): void {
        cur = i
        const t = tabs[i]
        hist = t.hist; fut = t.fut
        if (t.path !== path) { path = ""; go(t.path, true) }
        else br.forceActiveFocus()
        search.text = t.q
        br.deep = t.deep
        br.restoreState(t)
        tabsRev++; histRev++
    }
    function switchTo(i: int): void {
        if (i < 0 || i >= tabs.length || i === cur) return
        tabs[cur] = snap()
        nextAside = -1
        enterTab(i)
    }
    function cycle(d: int): void { if (tabs.length > 1) switchTo((cur + d + tabs.length) % tabs.length) }
    function newTab(p: string, front: bool): void {
        if (p === "") return
        const at = !front && nextAside > cur ? nextAside : cur + 1
        const t = tabs.slice()
        if (front) t[cur] = snap()
        t.splice(at, 0, { path: p, hist: [], fut: [], sel: [], y: 0, q: "", deep: false })
        tabs = t
        if (front) { nextAside = -1; enterTab(at) }
        else { nextAside = at + 1; tabsRev++ }
    }
    function openAside(rows: var): void {
        if (!inTrash && rows.length && rows.every(r => r.dir)) rows.forEach(r => newTab(r.path, false))
        else openRows(rows)
    }
    function closeTab(i: int): void {
        if (tabs.length <= 1) { win.visible = false; return }
        closed.push({ at: i, t: i === cur ? snap() : tabs[i] })
        if (closed.length > 10) closed.shift()
        nextAside = -1
        const t = tabs.slice()
        t.splice(i, 1)
        tabs = t
        if (i === cur) enterTab(Math.min(i, t.length - 1))   // a da direita, ou a ultima
        else { if (i < cur) cur--; tabsRev++ }
    }
    function reopenTab(): void {
        const c = closed.pop()
        if (!c) return
        const t = tabs.slice()
        t[cur] = snap()
        const at = Math.min(c.at, t.length)
        t.splice(at, 0, c.t)
        tabs = t
        nextAside = -1
        enterTab(at)
    }
    // sem a Minebar (Theme.bars.on): a janela avisa que desenha a propria moldura (sem pedido de decoracao ao sistema; o plugin
    // minebars respeita) e a faixa das abas, no topo, faz o papel da barra: arrastar move, clique duplo maximiza, os botoes no
    // estilo da Minebar (WinButtons). Minimizar e maximizar pelo pedido do proprio app (xdg), que o plugin trata como os botoes dela
    readonly property bool ownBar: !!(Theme.bars && Theme.bars.on)
    // O Quickshell pode associar a QWindow depois de completar o delegate no Instantiator.
    readonly property var nativeWindow: contentItem.Window.window
    function applyFrame(): void {
        const w = nativeWindow
        if (!w) return
        const f = ownBar ? (w.flags | Qt.FramelessWindowHint) : (w.flags & ~Qt.FramelessWindowHint)
        if (f !== w.flags) w.flags = f
    }
    onNativeWindowChanged: applyFrame()
    onOwnBarChanged: applyFrame()
    // com a barra propria (modo tradicional), quem sabe se a janela esta maximizada e o plugin da Minebar, como no botao dela: o
    // estado do Qt fica trocado (a janela nova ja nasce "maximizada" para ele), e alternar por ele pedia restaurar uma janela
    // normal, pedido que o plugin ignora; a janela maximizada nunca voltava ao tamanho de antes
    function toggleMax(): void {
        if (ownBar) Quickshell.execDetached(["hyprctl", "eval", "hl.plugin.minebars.maximize()"])
        else maximized = !maximized
    }
    Component.onCompleted: {
        const s = start !== "" ? start.replace(/^file:\/\//, "").replace(/\/+$/, "") || "/" : Places.home
        go(s, false)
        // passaram um arquivo: abre a pasta dele com ele selecionado
        if (s !== "trash:") Helper.req("info", { path: s }, r => { if (!r.error && !r.isDir) { win.path = ""; win.go(Helper.parent(s), true); br.expect(s, false) } })
    }

    // ---------- acoes ----------
    readonly property var sel: br.selRows
    readonly property bool inTrash: br.mode === "trash"
    function openRows(rows: var): void {
        if (!rows.length) return
        if (inTrash) { preview.show(rows[0]); return }
        const dirs = rows.filter(r => r.dir), files = rows.filter(r => !r.dir)
        if (dirs.length === 1 && !files.length) { go(dirs[0].path, false); return }
        for (const d of dirs.slice(0, 8)) spawn(d.path)
        for (const f of files.slice(0, 20)) Helper.open(f.path)
    }
    function trashSel(): void {
        if (!sel.length) return
        if (inTrash) { askDelete(sel); return }
        Helper.trash(sel.map(r => r.path), null)
    }
    function askDelete(rows: var): void {
        ask.show(rows.length === 1 ? "Excluir “" + rows[0].name + "” para sempre?" : "Excluir " + rows.length + " itens para sempre?",
            "Não dá para desfazer.", "Excluir", () => Helper.run("delete", { uris: rows.map(r => r.uri) }, "Excluindo", r => Helper.errs(r)))
    }
    function emptyTrash(): void {
        ask.show("Esvaziar a lixeira?", "Todos os itens da lixeira serão apagados para sempre. Não dá para desfazer.", "Esvaziar",
            () => Helper.run("emptytrash", {}, "Esvaziando a lixeira", r => { if (!Helper.errs(r)) Helper.note("Lixeira vazia", false, false) }))
    }
    function restoreSel(): void { if (sel.length) Helper.restore(sel.map(r => [r.orig, r.uri]), null) }
    function newFolder(file: bool): void {
        if (br.mode !== "folder") return
        Helper.create(path, !file, r => { if ((r.created || []).length) br.expect(r.created[0], true) })
    }
    // cor de pasta: vale para todas as pastas selecionadas; "" volta ao tom do tema
    function setColor(rows: var, value: string): void {
        const ps = rows.filter(r => r.dir).map(r => r.path)
        if (ps.length) Helper.req("setcolor", { paths: ps, value: value }, r => { Helper.errs(r); br.loadColors() })
    }
    function colorOf(rows: var): string {
        const vs = rows.filter(r => r.dir).map(r => br.colors[r.path] ?? "")
        return vs.every(v => v === vs[0]) ? (vs[0] ?? "") : "mixed"
    }
    function copyPaths(): void { if (sel.length) { Quickshell.clipboardText = sel.map(r => r.path).join("\n"); Helper.note("Caminho copiado", false, false) } }
    function renameAt(i: int): void {
        const r = br.rowAt(i)
        if (!r || inTrash) return
        const it = br.view.itemAtIndex(i)
        const pt = it ? it.mapToItem(win.contentItem, it.width / 2, it.height) : Qt.point(-1, -1)
        renamer.row = r
        renamer.err = ""
        renamer.at = Qt.point(pt.x, pt.y + 4)
        renamer.title = r.dir ? "Renomear pasta" : "Renomear"
        renamer.open()
        nameField.text = r.name
        const dot = r.dir ? -1 : r.name.lastIndexOf(".")
        nameField.select(0, dot > 0 ? dot : r.name.length)
        nameField.forceActiveFocus()
    }
    function doRename(): void {
        const r = renamer.row, n = nameField.text.trim()
        if (!r || n === "" || n === r.name) { renamer.close(); br.forceActiveFocus(); return }
        Helper.rename(r.path, n, res => {
            if ((res.errors || []).length) { renamer.err = res.errors[0].msg; return }
            renamer.close()
            br.forceActiveFocus()
            if ((res.moved || []).length) br.expect(res.moved[0][1], false)
        })
    }

    // busca: um icone na barra que abre o campo no lugar (Ctrl+F); fecha sozinha ao perder o foco sem texto
    property bool searchOpen: false
    function openSearch(): void { if (inTrash) return; searchOpen = true; search.forceActiveFocus(); search.selectAll() }
    function viewIcon(): string { return viewMode === "list" ? "list" : viewMode === "compact" ? "compact" : "grid" }
    function viewPick(): void {
        const p = viewBtn.mapToItem(win.contentItem, viewBtn.width - 252, viewBtn.height + 6)
        const viewAs = (v, t, ic, keys) => ({ text: t, icon: ic, on: viewMode === v, keys: keys, act: () => setView(v) })
        menu.show([viewAs("grid", "Grade", "grid", "Ctrl+1"), viewAs("list", "Lista", "list", "Ctrl+2"), viewAs("compact", "Lista compacta", "compact", "Ctrl+3")], p.x, p.y)
    }

    property bool inspectorOpen: false
    Component { id: propertiesWindow; PropertiesWindow {} }
    function showProperties(rows: var): void {
        if (!rows.length && (!path || inTrash)) return
        const targets = rows.length ? rows.slice() : [{ path: path, name: Places.title(path), dir: true }]
        const dialog = propertiesWindow.createObject(win.contentItem, {
            transientParent: win.nativeWindow, targets: targets, colors: br.colors
        })
        if (dialog) dialog.show()
    }

    function itemMenu(rows: var, x: real, y: real): void {
        const one = rows.length === 1 ? rows[0] : null
        const p = br.mapToItem(win.contentItem, x, y)
        if (!rows.length) { bgMenu(p.x, p.y); return }
        if (inTrash) {
            menu.show([
                { text: "Restaurar", icon: "restore", act: restoreSel },
                { text: "Pré-visualizar", icon: "eye", keys: "Espaço", act: () => preview.show(rows[0]) },
                { sep: true },
                { text: "Excluir para sempre…", icon: "trash", danger: true, keys: "Del", act: () => askDelete(rows) },
                { text: "Propriedades", icon: "info", keys: "Alt+Enter", act: () => showProperties(rows) }
            ], p.x, p.y)
            return
        }
        menu.show([
            { text: "Abrir", icon: "openNew", keys: "Enter", act: () => openRows(rows) },
            { text: "Abrir em nova aba", icon: "plus", visible: rows.every(r => r.dir), act: () => rows.forEach(r => newTab(r.path, false)) },
            { text: "Abrir em nova janela", icon: "folderOpen", visible: !!one && one.dir, act: () => spawn(one.path) },
            { text: "Abrir com…", icon: "apps", visible: !!one && !one.dir, act: () => chooser.show(one) },
            { text: "Abrir local do item", icon: "folder", visible: br.mode === "search" && !!one, act: () => { const t = one.path; go(Helper.parent(t), false); br.expect(t, false) } },
            { sep: true },
            { text: "Recortar", icon: "cut", keys: "Ctrl+X", act: () => Helper.setClip(rows.map(r => r.path), true) },
            { text: "Copiar", icon: "copy", keys: "Ctrl+C", act: () => Helper.setClip(rows.map(r => r.path), false) },
            { text: "Colar dentro", icon: "paste", visible: !!one && one.dir, act: () => Helper.paste(one.path) },
            { text: "Renomear…", icon: "pencil", keys: "F2", visible: !!one, act: () => br.visitPaths([one.path], (path, i) => renameAt(i)) },
            { text: "Copiar caminho", icon: "link", act: copyPaths },
            { sep: true, visible: br.mode === "folder" && rows.some(r => r.dir) },
            { swatches: true, visible: br.mode === "folder" && rows.some(r => r.dir), current: colorOf(rows),
              pick: k => setColor(rows, k), custom: () => huePick.show(rows.filter(r => r.dir), colorOf(rows)) },
            { sep: true },
            { text: Places.isFav(one ? one.path : "") ? "Remover dos favoritos" : "Adicionar aos favoritos", icon: "star", visible: !!one && one.dir,
              act: () => Places.isFav(one.path) ? Places.removeFav(one.path) : Places.addFav(one.path) },
            { text: "Abrir terminal aqui", icon: "console", visible: !!one && one.dir, act: () => openTerminal(one.path) },
            { text: "Pré-visualizar", icon: "eye", keys: "Espaço", visible: !!one, act: () => preview.show(one) },
            { sep: true },
            { text: "Mover para a lixeira", icon: "trash", keys: "Del", danger: true, act: trashSel },
            { text: "Propriedades", icon: "info", keys: "Alt+Enter", act: () => showProperties(rows) }
        ], p.x, p.y)
    }
    function bgMenu(x: real, y: real): void {
        if (inTrash) {
            menu.show([{ text: "Esvaziar a lixeira…", icon: "trash", danger: true, enabled: br.count > 0, act: emptyTrash }], x, y)
            return
        }
        menu.show([
            { text: "Nova pasta", icon: "folderPlus", keys: "Ctrl+Shift+N", enabled: br.mode === "folder", act: () => newFolder(false) },
            { text: "Novo arquivo vazio", icon: "filePlus", enabled: br.mode === "folder", act: () => newFolder(true) },
            { text: "Colar", icon: "paste", keys: "Ctrl+V", enabled: br.mode === "folder", act: () => Helper.paste(path) },
            { sep: true },
            { text: "Selecionar tudo", icon: "selectAll", keys: "Ctrl+A", act: br.selectAll },
            { text: "Mostrar ocultos", on: Prefs.hidden, keys: "Ctrl+H", act: () => Prefs.hidden = !Prefs.hidden },
            { sep: true },
            { text: Places.isFav(path) ? "Remover dos favoritos" : "Adicionar aos favoritos", icon: "star", act: () => Places.isFav(path) ? Places.removeFav(path) : Places.addFav(path) },
            { text: "Abrir terminal aqui", icon: "console", keys: "F4", act: () => openTerminal(path) },
            { text: "Propriedades da pasta", icon: "info", act: () => showProperties([]) }
        ], x, y)
    }
    function mainMenu(): void {
        const p = moreBtn.mapToItem(win.contentItem, moreBtn.width - 252, moreBtn.height + 6)
        menu.show([
            { text: "Nova pasta", icon: "folderPlus", keys: "Ctrl+Shift+N", enabled: br.mode === "folder", act: () => newFolder(false) },
            { text: "Nova aba", icon: "plus", keys: "Ctrl+T", act: () => newTab(path, true) },
            { text: "Reabrir aba fechada", icon: "restore", keys: "Ctrl+Shift+T", visible: closed.length > 0, act: reopenTab },
            { text: "Nova janela", icon: "openNew", keys: "Ctrl+N", act: () => spawn(path) },
            { text: "Abrir terminal aqui", icon: "console", keys: "F4", enabled: !inTrash, act: () => openTerminal(path) },
            { sep: true },
            { text: "Exibir", icon: "eye", keys: "›", act: () => viewMenu(p.x, p.y) },
            { sep: true },
            { text: "Desfazer", icon: "undo", keys: "Ctrl+Z", enabled: Helper.undoLabel !== "", act: Helper.undo },
            { text: "Esvaziar a lixeira…", icon: "trash", danger: true, visible: inTrash, act: emptyTrash }
        ], p.x, p.y)
    }
    function viewMenu(x: real, y: real): void {
        const sortBy = (k, t) => ({ text: t, on: sortKey === k, act: () => setSort(k) })
        const viewAs = (v, t, keys) => ({ text: t, on: viewMode === v, keys: keys, act: () => setView(v) })
        const iconsAs = (v, t) => ({ text: t, on: Art.style === v, act: () => Helper.setIconStyle(v) })
        menu.show([
            { text: "Voltar ao menu", icon: "back", act: mainMenu },
            { text: "Inspetor", on: inspectorOpen, act: () => inspectorOpen = !inspectorOpen },
            { sep: true },
            sortBy("name", "Ordenar por nome"), sortBy("time", "Ordenar por data"), sortBy("size", "Ordenar por tamanho"), sortBy("type", "Ordenar por tipo"),
            { text: "Ordem inversa", on: rev, act: () => setRev(!rev) },
            { sep: true },
            viewAs("grid", "Grade", "Ctrl+1"), viewAs("list", "Lista", "Ctrl+2"), viewAs("compact", "Lista compacta", "Ctrl+3"),
            { sep: true },
            iconsAs("layers", "Ícones em camadas"), iconsAs("flat", "Ícones planos"), iconsAs("line", "Ícones em contorno"), iconsAs("system", "Ícones do sistema"),
            { sep: true },
            { text: "Mostrar ocultos", on: Prefs.hidden, keys: "Ctrl+H", act: () => Prefs.hidden = !Prefs.hidden },
            { text: "Barra lateral", on: Prefs.side, keys: "F9", act: () => Prefs.side = !Prefs.side }
        ], x, y)
    }
    function sideMenu(e: var, x: real, y: real): void {
        const p = side.mapToItem(win.contentItem, x, y)
        menu.show([
            { text: "Abrir", icon: "folderOpen", enabled: e.path !== "", act: () => go(e.path, false) },
            { text: "Abrir em nova aba", icon: "plus", enabled: e.path !== "", act: () => newTab(e.path, false) },
            { text: "Abrir em nova janela", icon: "openNew", enabled: e.path !== "" && e.path !== "trash:", act: () => spawn(e.path) },
            { text: "Remover dos favoritos", icon: "star", visible: e.fav, act: () => Places.removeFav(e.path) },
            { text: "Abrir terminal aqui", icon: "console", visible: e.path !== "" && e.path !== "trash:", act: () => openTerminal(e.path) },
            { text: "Montar", icon: "disk", visible: !!e.dev && !e.dev.mounted, act: () => side.mountAndGo(e.dev) },
            { text: e.dev && e.dev.canEject ? "Ejetar" : "Desmontar", icon: "eject", visible: !!e.dev && e.dev.mounted, act: () => side.eject(e.dev) },
            { text: "Esvaziar a lixeira…", icon: "trash", danger: true, visible: e.path === "trash:", act: emptyTrash }
        ], p.x, p.y)
    }

    // ---------- atalhos (os de selecao/edicao so com a lista em foco: nos campos valem os do texto) ----------
    component Key: Shortcut { context: Qt.WindowShortcut }
    Key { sequence: "Ctrl+L"; onActivated: pathBar.edit() }
    Key { sequence: "F6"; onActivated: pathBar.edit() }
    Key { sequence: "Ctrl+F"; onActivated: win.openSearch() }
    Key { sequence: "Ctrl+H"; onActivated: Prefs.hidden = !Prefs.hidden }
    Key { sequence: "Alt+."; onActivated: Prefs.hidden = !Prefs.hidden }
    Key { sequence: "Ctrl+N"; onActivated: win.spawn(win.path) }
    Key { sequence: "Ctrl+W"; onActivated: win.closeTab(win.cur) }
    Key { sequence: "Ctrl+T"; onActivated: win.newTab(win.path, true) }
    Key { sequence: "Ctrl+Shift+T"; onActivated: win.reopenTab() }
    Key { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: win.cycle(1) }
    Key { sequences: ["Ctrl+Shift+Tab", "Ctrl+Shift+Backtab", "Ctrl+Backtab", "Ctrl+PgUp"]; onActivated: win.cycle(-1) }
    Key { sequence: "Alt+Left"; onActivated: win.back() }
    Key { sequence: "Alt+Right"; onActivated: win.forward() }
    Key { sequence: "Alt+Up"; onActivated: win.up() }
    Key { sequence: "Alt+Home"; onActivated: win.go(Places.home, false) }
    Key { sequence: "Ctrl+Shift+N"; onActivated: win.newFolder(false) }
    Key { sequence: "Ctrl+1"; onActivated: win.setView("grid") }
    Key { sequence: "Ctrl+2"; onActivated: win.setView("list") }
    Key { sequence: "Ctrl+3"; onActivated: win.setView("compact") }
    Key { sequence: "F4"; onActivated: win.openTerminal(win.path) }
    Key { sequence: "Ctrl+Alt+T"; onActivated: win.openTerminal(win.path) }
    Key { sequence: "Ctrl+="; onActivated: Prefs.zoom = Math.min(Prefs.sizes.length - 1, Prefs.zoom + 1) }
    Key { sequence: "Ctrl++"; onActivated: Prefs.zoom = Math.min(Prefs.sizes.length - 1, Prefs.zoom + 1) }
    Key { sequence: "Ctrl+-"; onActivated: Prefs.zoom = Math.max(0, Prefs.zoom - 1) }
    Key { sequence: "Ctrl+0"; onActivated: Prefs.zoom = 1 }
    Key { sequence: "F5"; onActivated: br.refresh() }
    Key { sequence: "Ctrl+R"; onActivated: br.refresh() }
    Key { sequences: ["Alt+Return", "Alt+Enter"]; onActivated: win.showProperties(win.sel) }
    Key { sequence: "F9"; onActivated: Prefs.side = !Prefs.side }
    Key { sequence: "Ctrl+Z"; enabled: br.activeFocus; onActivated: Helper.undo() }
    Key { sequence: "Ctrl+C"; enabled: br.activeFocus && !win.inTrash; onActivated: if (win.sel.length) Helper.setClip(win.sel.map(r => r.path), false) }
    Key { sequence: "Ctrl+X"; enabled: br.activeFocus && !win.inTrash; onActivated: if (win.sel.length) Helper.setClip(win.sel.map(r => r.path), true) }
    Key { sequence: "Ctrl+V"; enabled: br.activeFocus && br.mode === "folder"; onActivated: Helper.paste(win.path) }
    Key { sequence: "Delete"; enabled: br.activeFocus; onActivated: win.trashSel() }
    Key { sequence: "Shift+Delete"; enabled: br.activeFocus; onActivated: win.trashSel() }
    Key { sequence: "Backspace"; enabled: br.activeFocus; onActivated: win.up() }
    Key { sequence: "Ctrl+Shift+C"; enabled: br.activeFocus; onActivated: win.copyPaths() }

    // ---------- moldura de vidro ----------
    readonly property int gut: 10
    readonly property int winR: Math.round(13 * Theme.v("roundness", 100) / 100)
    Rectangle {   // vidro fosco claro da janela inteira (o Hyprland desfoca o que esta atras); no Liquid Glass so do lado do conteudo,
        // que fica como antes (a Apple: vidro na navegacao, nunca no conteudo); a lateral mostra o vidro do compositor
        x: Theme.liquid && Prefs.side ? side.width : 0
        width: parent.width - x
        height: parent.height
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.liquid ? Qt.rgba(Theme.winTop.r, Theme.winTop.g, Theme.winTop.b, 1) : Theme.winTop }
            GradientStop { position: 1; color: Theme.liquid ? Qt.rgba(Theme.winBot.r, Theme.winBot.g, Theme.winBot.b, 1) : Theme.winBot }
        }
    }
    Rectangle {   // Liquid Glass: lateral de ponta a ponta na altura da janela, encostada na borda: os cantos de fora sao os da propria
        // janela (o compositor recorta), o lado do conteudo e reto; quase transparente, mostra o desktop desfocado (Finder do macOS Tahoe)
        visible: Theme.liquid && Prefs.side
        width: side.width
        height: parent.height
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Theme.light ? 0.18 : 0.22)
    }
    Frost { x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height; radius: sheet.radius; shadow: 18; lens: false
        liquidFill: Qt.rgba(1, 1, 1, Theme.light ? 0.24 : 0.05) }

    // barra da janela (so sem a Minebar): o vazio da faixa das abas e o topo da lateral arrastam; clique duplo maximiza. O
    // arrasto so comeca depois de 4 px (comecar no clique tirava o segundo clique do clique duplo)
    MouseArea {
        id: dragBar
        width: parent.width; height: strip.height
        enabled: win.ownBar
        property point p0
        property bool moving: false
        onPressed: m => { p0 = Qt.point(m.x, m.y); moving = false }
        onPositionChanged: m => { if (pressed && !moving && Math.hypot(m.x - p0.x, m.y - p0.y) > 4) { moving = true; win.startSystemMove() } }
        onDoubleClicked: win.toggleMax()
        HoverHandler { id: barHov }
    }
    Sidebar {
        id: side
        topPad: win.ownBar && wbtn.atLeft && Prefs.side ? strip.height - 6 : 0
        visible: Prefs.side
        width: visible ? 224 : 0
        height: parent.height
        current: win.path
        onGo: p => win.go(p, false)
        onAside: p => win.newTab(p, false)
        onMenuAt: (e, x, y) => win.sideMenu(e, x, y)
    }

    // ---------- barra de ferramentas ----------
    Item {
        id: bar
        z: Theme.liquid ? 3 : 0   // Liquid Glass: flutua por cima da folha (o conteudo passa por baixo)
        property var liquidBlur: win.liquidBlurSrc
        y: strip.height
        x: side.width + (Prefs.side ? 0 : 8)
        width: parent.width - x - 8
        height: 54
        Row {
            id: lefts
            x: Prefs.side ? 10 : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            IconBtn { icon: "menu"; tip: Prefs.side ? "Esconder a barra lateral (F9)" : "Mostrar a barra lateral (F9)"; onClicked: Prefs.side = !Prefs.side }
            IconBtn { icon: "back"; tip: "Voltar (Alt+←)"; enabled: (win.histRev, win.hist.length > 0); onClicked: win.back() }
            IconBtn { icon: "forward"; tip: "Avançar (Alt+→)"; enabled: (win.histRev, win.fut.length > 0); onClicked: win.forward() }
        }
        PathBar {
            id: pathBar
            anchors { left: lefts.right; leftMargin: 10; right: rights.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            path: win.path
            onGo: p => win.go(p, false)
            onDone: br.forceActiveFocus()
        }
        Row {
            id: rights
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            IconBtn { id: searchBtn; visible: !win.searchOpen; icon: "search"; tip: "Buscar (Ctrl+F)"; on: br.deep; enabled: !win.inTrash; onClicked: win.openSearch() }
            Item {
                visible: win.searchOpen
                width: Math.min(280, bar.width * 0.3); height: 38
                anchors.verticalCenter: parent.verticalCenter
                Field {
                    id: search
                    anchors.fill: parent
                    leftPadding: 32
                    rightPadding: text !== "" ? 30 : 10
                    placeholderText: br.deep ? "Buscar nas subpastas" : "Buscar nesta pasta"
                    enabled: !win.inTrash
                    onTextChanged: { br.filter = text; if (text === "") br.deep = false; else win.searchOpen = true }
                    onAccepted: if (text !== "") br.deep = true
                    onActiveFocusChanged: if (!activeFocus && text === "") win.searchOpen = false
                    Keys.onEscapePressed: { text = ""; win.searchOpen = false; br.forceActiveFocus() }
                    Keys.onDownPressed: { br.forceActiveFocus(); br.step(0, 0, false) }
                    Glyph { x: 9; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 16; color: br.deep ? Theme.accent : Theme.muted }
                    IconBtn {
                        visible: search.text !== ""
                        anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                        width: 26; height: 26; icon: "close"; size: 14; tone: Theme.muted
                        onClicked: { search.text = ""; win.searchOpen = false; br.forceActiveFocus() }
                    }
                }
            }
            IconBtn { id: viewBtn; icon: win.viewIcon(); tip: "Modo de exibição"; onClicked: win.viewPick() }
            Item {
                id: jobsBtn
                width: visible ? 36 : 0; height: 34
                visible: Helper.jobs.count > 0 && (win.jobsLate || jobsPop.visible)
                readonly property real frac: { let d = 0, t = 0; for (let i = 0; i < Helper.jobs.count; i++) { const j = Helper.jobs.get(i); if (j.state === "run") { d += j.done; t += j.total } } return t > 0 ? d / t : (Helper.busy ? 0 : 1) }
                IconBtn { anchors.fill: parent; icon: Helper.busy ? "" : "check"; tip: "Operações"; on: jobsPop.visible; onClicked: jobsPop.visible = !jobsPop.visible }
                Shape {
                    anchors.centerIn: parent
                    width: 20; height: 20
                    visible: Helper.busy > 0
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { strokeColor: Theme.fillHi; strokeWidth: 3; fillColor: "transparent"; PathAngleArc { centerX: 10; centerY: 10; radiusX: 8; radiusY: 8; startAngle: 0; sweepAngle: 360 } }
                    ShapePath { strokeColor: Theme.accent; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathAngleArc { centerX: 10; centerY: 10; radiusX: 8; radiusY: 8; startAngle: -90; sweepAngle: Math.max(8, 360 * jobsBtn.frac) } }
                }
            }
            IconBtn { id: moreBtn; icon: "dots"; tip: "Menu"; onClicked: win.mainMenu() }
        }
    }
    // ---------- abas: no topo, sempre a vista (com uma so, sem o X: fechar a ultima fecha a janela); sem a Minebar, e a barra ----------
    Item {
        id: strip
        readonly property real lead: win.ownBar && wbtn.atLeft ? Math.max(3, wbtn.width + 6 - x) : 3
        readonly property real trail: win.ownBar && !wbtn.atLeft ? Math.max(0, x + width - wbtn.x + 6) : 0
        readonly property real room: width - lead - trail - addTab.width - 14
        readonly property real tabW: Math.max(110, Math.min(240, (room - (win.tabs.length - 1) * 4) / win.tabs.length))
        x: bar.x
        width: bar.width
        visible: height > 0
        height: win.tabs.length > 1 ? 46 : win.ownBar ? Math.max(wbtn.height + 8, 36) : 0
        ListView {
            id: tabList
            x: strip.lead
            y: 8
            width: Math.min(contentWidth, strip.room + 4)
            height: 34
            orientation: ListView.Horizontal
            spacing: 4
            clip: true
            interactive: contentWidth > width
            boundsBehavior: Flickable.StopAtBounds
            visible: win.tabs.length > 1
            model: win.tabs.length
            delegate: Rectangle {
                id: tb
                required property int index
                readonly property bool on: index === win.cur
                readonly property string tpath: (win.tabsRev, on ? win.path : (win.tabs[index] ? win.tabs[index].path : ""))
                width: strip.tabW
                height: 34
                radius: 9
                color: tdrop.containsDrag ? Theme.tint(0.14) : on ? Theme.fillHi : tma.containsMouse ? Theme.hover : "transparent"
                Behavior on color { enabled: tb.visible; ColorAnimation { duration: 110 } }
                Txt {
                    x: 14
                    width: parent.width - x - 32
                    anchors.verticalCenter: parent.verticalCenter
                    text: Places.title(tb.tpath)
                    elide: Text.ElideRight
                    color: tb.on ? Theme.text : Theme.muted
                    font.weight: tb.on ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    id: tma
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: m => { if (m.button !== Qt.MiddleButton) win.switchTo(tb.index); else if (win.tabs.length > 1) win.closeTab(tb.index) }
                    onContainsMouseChanged: Tips.show(tb, containsMouse && tb.tpath !== "trash:" ? tb.tpath : "")
                }
                IconBtn {
                    id: tclose
                    visible: win.tabs.length > 1 && (tb.on || tma.containsMouse || hovered)
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    width: 26; height: 26; radius: 8; icon: "close"; size: 13; tone: Theme.muted
                    tip: "Fechar a aba (Ctrl+W)"
                    onClicked: win.closeTab(tb.index)
                }
                // soltar na aba: move (de dentro) ou copia (de outro app) para a pasta dela; segurar em cima abre a aba
                DropArea {
                    id: tdrop
                    anchors.fill: parent
                    onEntered: d => { if (!d.hasUrls || tb.tpath === "trash:") d.accepted = false; else if (!tb.on) holdT.restart() }
                    onExited: holdT.stop()
                    onDropped: d => {
                        holdT.stop()
                        const target = tb.tpath
                        const paths = d.urls.map(u => u.toString()).filter(u => u.startsWith("file://")).map(u => Places.fromUri(u)).filter(p => p !== "" && p !== target)
                        const move = d.source === br.dragItem ? d.proposedAction !== Qt.CopyAction : d.proposedAction === Qt.MoveAction
                        if (!paths.length || (move && paths.every(p => Helper.parent(p) === target))) return
                        Helper.transfer(paths, target, move, null)
                        d.acceptProposedAction()
                    }
                    Timer { id: holdT; interval: 600; onTriggered: win.switchTo(tb.index) }
                }
            }
        }
        Connections {
            target: win
            function onCurChanged() { Qt.callLater(() => tabList.positionViewAtIndex(win.cur, ListView.Contain)) }
        }
        IconBtn {
            id: addTab
            visible: win.tabs.length > 1
            x: tabList.x + tabList.width + 4
            y: tabList.y
            width: 34; height: 34; radius: 11; icon: "plus"; size: 17; tone: Theme.muted
            tip: "Nova aba (Ctrl+T)"
            onClicked: win.newTab(win.path, true)
        }
    }
    WinButtons {
        id: wbtn
        visible: win.ownBar
        barHovered: barHov.hovered
        x: atLeft ? 0 : parent.width - width
        anchors.top: parent.top
        onMinimize: win.minimized = true
        onMaximize: win.toggleMax()
        onClose: win.visible = false
    }
    // a barra de progresso so aparece se a operacao passa de 500 ms (Dolphin)
    property bool jobsLate: false
    Timer { id: lateT; interval: 500; onTriggered: win.jobsLate = Helper.busy > 0 }
    Connections {
        target: Helper
        function onBusyChanged() { if (Helper.busy > 0 && !win.jobsLate) lateT.restart() }
    }
    Connections {
        target: Helper.jobs
        function onCountChanged() { if (Helper.jobs.count === 0) { win.jobsLate = false; jobsPop.visible = false } }
    }

    // Liquid Glass: borda de rolagem (Apple: "desfoca e reduz a opacidade do conteudo" sob a barra): na faixa de cima o conteudo nitido
    // some por baixo do fundo da janela, em rampa, e volta desfocado (MultiEffect com mascara). A mesma camada desfocada e a textura
    // que as lentes de vidro da barra leem; ela fica visivel na tela (escondida, o MultiEffect entregava a imagem sem desfoque).
    // So existe com Theme.liquid (Loader): senao o MultiEffect e a textura viva ficariam trabalhando a toa
    // a faixa entra aos poucos nos primeiros 40 px de rolagem (antes ligava de uma vez ao sair do topo)
    readonly property real scrollFade: br.view ? Math.max(0, Math.min(1, (br.view.contentY - (br.view.originY - br.view.topMargin)) / 40)) : 0
    // a cor da folha por baixo do conteudo (fundo opaco + o veu da folha), para a faixa nao virar um degrade escuro
    readonly property color paper: Qt.tint(Qt.rgba(Theme.winTop.r, Theme.winTop.g, Theme.winTop.b, 1), Qt.rgba(1, 1, 1, Theme.light ? 0.24 : 0.05))
    readonly property real bandH: bar.height + 24
    readonly property var liquidBlurSrc: bandLoader.item ? bandLoader.item.blur : null
    Loader {
        id: bandLoader
        z: 2
        active: Theme.liquid
        sourceComponent: Item {
            readonly property var blur: contentBlur
            Rectangle {
                x: sheet.x; y: sheet.y; width: sheet.width; height: win.bandH
                visible: win.scrollFade > 0
                opacity: win.scrollFade
                gradient: Gradient {
                    GradientStop { position: 0; color: win.paper }
                    GradientStop { position: 0.55; color: win.paper }
                    GradientStop { position: 1; color: Qt.rgba(win.paper.r, win.paper.g, win.paper.b, 0) }
                }
            }
            Item {
                id: bandMaskItem
                width: sheet.width; height: sheet.height
                Rectangle {
                    width: parent.width; height: win.bandH
                    gradient: Gradient {
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 0.55; color: "white" }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }
            ShaderEffectSource { id: bandMask; sourceItem: bandMaskItem; hideSource: true; width: 0; height: 0 }
            MultiEffect {
                id: contentBlurFx
                x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height
                opacity: Math.max(0.001, win.scrollFade)   // sempre na cena: as lentes leem dela mesmo antes de rolar
                source: sheet
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 48
                saturation: 0.15
                maskEnabled: true
                maskSource: bandMask
            }
            ShaderEffectSource { id: contentBlur; sourceItem: contentBlurFx; live: true; width: 0; height: 0 }
        }
    }

    // ---------- conteudo (quase solido) ----------
    Rectangle {
        id: sheet
        x: bar.x - (Prefs.side ? 0 : 2)
        y: Theme.liquid ? bar.y : bar.y + bar.height   // Liquid Glass: a folha passa por baixo da barra de ferramentas
        width: parent.width - x - win.gut
        height: parent.height - y - win.gut
        radius: Theme.frostR - 2
        color: "transparent"
        clip: true

        // faixa da lixeira / da busca recursiva
        Rectangle {
            id: banner
            y: Theme.liquid ? bar.height : 0
            visible: win.inTrash || br.mode === "search"
            width: parent.width
            height: visible ? 44 : 0
            color: Theme.fill
            Txt {
                x: 16; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - bannerBtns.width - 24
                elide: Text.ElideRight
                color: Theme.muted
                text: win.inTrash ? "Os itens ficam aqui até você esvaziar a lixeira."
                    : (br.searching ? "Buscando “" + br.filter + "” em " + Places.title(win.path) + "…" : br.count + (br.count === 1 ? " resultado" : " resultados") + " para “" + br.filter + "” em " + Places.title(win.path) + " e subpastas")
            }
            Row {
                id: bannerBtns
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 6
                Btn { visible: win.inTrash && win.sel.length > 0; text: "Restaurar"; icon: "restore"; height: 30; onClicked: win.restoreSel() }
                Btn { visible: win.inTrash; text: "Esvaziar"; kind: "danger"; height: 30; enabled: br.count > 0; onClicked: win.emptyTrash() }
                Btn { visible: br.mode === "search"; text: "Só nesta pasta"; kind: "ghost"; height: 30; onClicked: br.deep = false }
            }
        }
        Browser {
            id: br
            anchors { top: Theme.liquid ? parent.top : banner.bottom; left: parent.left; right: inspector.left; rightMargin: inspector.active ? 4 : 0; bottom: status.top }
            topInset: Theme.liquid ? banner.y + banner.height : 0
            path: win.path
            viewMode: win.viewMode
            sortKey: win.sortKey
            rev: win.rev
            onSortBy: k => win.setSort(k)
            focus: true
            onActivate: rows => win.openRows(rows)
            onAside: rows => win.openAside(rows)
            onMenuAt: (rows, x, y) => win.itemMenu(rows, x, y)
            onRenameAt: i => win.renameAt(i)
            onPreview: if (win.sel.length) preview.show(win.sel[win.sel.length - 1])
            function refresh(): void { const p = path; path = ""; path = Qt.binding(() => win.path) }
        }
        Loader {
            id: inspector
            active: win.inspectorOpen
            anchors { top: banner.bottom; right: parent.right; bottom: status.top; margins: active ? 10 : 0 }
            width: active ? Math.min(300, parent.width * 0.34) : 0
            sourceComponent: Props {
                inspector: true
                rows: win.sel; folder: win.path; colors: br.colors
                onDismissed: win.inspectorOpen = false
            }
        }
        Item {
            id: status
            anchors.bottom: parent.bottom
            width: parent.width
            height: 30
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            Txt {
                anchors { left: parent.left; leftMargin: 14; right: freeSpace.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                font.pixelSize: 12; color: Theme.muted; elide: Text.ElideRight
                text: br.selectionSummary
            }
            Txt { id: freeSpace; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } font.pixelSize: 12; color: Theme.muted; text: win.free }
        }

        // aviso com desfazer (um novo substitui o anterior; Nautilus)
        Rectangle {
            id: toast
            property bool undoable: false
            property bool bad: false
            property string msg: ""
            property real prog: 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: status.y - height - 12 + (1 - prog) * 10
            width: Math.min(parent.width - 40, tRow.width + 28)
            height: 40
            radius: 20
            visible: prog > 0
            opacity: prog
            color: Theme.cardHi
            border.width: 1
            border.color: bad ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.6) : Theme.line
            function show(t: string, u: bool, b: bool): void { msg = t; undoable = u; bad = b; tIn.restart(); tTimer.restart() }
            NumberAnimation { id: tIn; target: toast; property: "prog"; to: 1; duration: Theme.dur(160); easing.type: Easing.OutCubic }
            NumberAnimation { id: tOut; target: toast; property: "prog"; to: 0; duration: Theme.dur(140); easing.type: Easing.InCubic }
            Timer { id: tTimer; interval: toast.undoable || toast.bad ? 6000 : 3000; onTriggered: tOut.restart() }
            Row {
                id: tRow
                anchors.centerIn: parent
                spacing: 12
                Glyph { visible: toast.bad; anchors.verticalCenter: parent.verticalCenter; name: "alert"; size: 16; color: Theme.danger }
                Txt { anchors.verticalCenter: parent.verticalCenter; text: toast.msg; width: Math.min(implicitWidth, sheet.width - 200); elide: Text.ElideMiddle }
                Btn { visible: toast.undoable; anchors.verticalCenter: parent.verticalCenter; height: 28; text: "Desfazer"; kind: "ghost"; onClicked: { tOut.restart(); Helper.undo() } }
            }
        }
    }
    Connections {
        target: Helper
        function onNote(t, u, b) { toast.show(t, u, b) }
        function onConflict(c) { conflict.queue.push(c); if (!conflict.visible) conflict.next() }
        function onResolved(j) { if (conflict.c && conflict.c.job === j) conflict.next() }
    }

    // ---------- operacoes em andamento ----------
    Rectangle {
        id: jobsPop
        visible: false
        z: 45
        readonly property point at: jobsBtn.mapToItem(win.contentItem, jobsBtn.width, jobsBtn.height)
        x: Math.max(8, at.x - width); y: at.y + 6
        width: 340
        height: jobsCol.height + 20
        radius: Theme.radius + 2
        color: Theme.card
        border.width: 1
        border.color: Theme.line
        Column {
            id: jobsCol
            x: 14; y: 10
            width: parent.width - 28
            spacing: 12
            Repeater {
                model: Helper.jobs
                delegate: Column {
                    id: jd
                    required property int job
                    required property string label
                    required property string state
                    required property real done
                    required property real total
                    required property int files
                    required property int nfiles
                    required property string name
                    width: jobsCol.width
                    spacing: 5
                    Item {
                        width: parent.width; height: 22
                        Txt { width: parent.width - 30; anchors.verticalCenter: parent.verticalCenter; text: jd.label; elide: Text.ElideRight; font.weight: Font.Medium }
                        IconBtn {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 24; height: 24; size: 14
                            icon: jd.state === "done" ? "check" : "close"
                            tone: jd.state === "done" ? Theme.accent : Theme.muted
                            tip: jd.state === "done" ? "" : "Cancelar"
                            onClicked: if (jd.state !== "done") Helper.cancelJob(jd.job)
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 5; radius: 3; color: Theme.fillHi
                        Rectangle { height: parent.height; radius: 3; color: Theme.accent; width: jd.state === "done" ? parent.width : jd.total > 0 ? parent.width * jd.done / jd.total : 0 }
                    }
                    Txt {
                        width: parent.width; elide: Text.ElideMiddle; font.pixelSize: 11; color: Theme.muted
                        text: jd.state === "prep" ? "Preparando…" : jd.state === "done" ? "Concluído"
                            : U.size(jd.done) + " de " + U.size(jd.total) + (jd.nfiles > 1 ? " · " + jd.files + "/" + jd.nfiles : "") + (jd.name ? " · " + jd.name : "")
                    }
                }
            }
        }
    }

    // ---------- camadas por cima ----------
    Preview {
        id: preview
        onNavigate: (dx, dy) => { br.step(dx, dy, false); if (win.sel.length) preview.show(win.sel[0]) }
        onOpenIt: if (preview.row) win.openRows([preview.row])
        onVisibleChanged: if (!visible) br.forceActiveFocus()
    }
    PopMenu { id: menu; onVisibleChanged: if (!visible && !renamer.visible && !chooser.visible && !ask.visible) br.forceActiveFocus() }

    Modal {
        id: renamer
        property var row: null
        property string err: ""
        dim: false
        cardWidth: 340
        onDismissed: { close(); br.forceActiveFocus() }
        Field { id: nameField; width: parent.width; onAccepted: win.doRename(); Keys.onEscapePressed: renamer.dismissed() }
        Txt { visible: renamer.err !== ""; width: parent.width; text: renamer.err; color: Theme.danger; wrapMode: Text.Wrap; font.pixelSize: 12 }
        buttons: [
            Btn { text: "Cancelar"; kind: "ghost"; onClicked: renamer.dismissed() },
            Btn { text: "Renomear"; kind: "accent"; onClicked: win.doRename() }
        ]
    }

    Modal {
        id: ask
        property var ok: null
        property alias okText: okBtn.text
        function show(t: string, s: string, o: string, fn: var): void { title = t; subtitle = s; okText = o; ok = fn; open() }
        cardWidth: 400
        onDismissed: close()
        buttons: [
            Btn { text: "Cancelar"; kind: "ghost"; onClicked: ask.close() },
            Btn { id: okBtn; kind: "danger"; onClicked: { ask.close(); if (ask.ok) ask.ok() } }
        ]
    }

    Modal {
        id: chooser
        property var row: null
        readonly property var picker: appList.item
        title: "Abrir com"
        cardWidth: 440
        function show(r: var): void {
            if (!r) return
            row = r
            open()
            appList.item?.forceActiveFocus()
        }
        onDismissed: if (!picker?.writeId) close()
        Loader {
            id: appList
            width: parent.width; height: Math.min(390, Math.max(150, chooser.height - 110))
            active: chooser.visible && !!chooser.row
            sourceComponent: AppPicker {
                path: chooser.row.path
                onDismissed: chooser.close()
                onFinished: chooser.close()
            }
        }
    }

    // conflito: um de cada vez, com "aplicar aos proximos"; substituir manda o que ja existe para a lixeira
    Modal {
        id: conflict
        property var c: null
        property var queue: []
        function next(): void {
            c = queue.length ? queue.shift() : null
            if (c) { title = "Já existe “" + Helper.base(c.dst) + "”"; subtitle = "em " + Helper.parent(c.dst).replace(Places.home, "~"); allBox.checked = false; open() }
            else close()
        }
        function answer(a: string): void { const cc = c; if (!cc) return; c = null; Helper.resolve(cc.job, a, allBox.checked); next() }
        cardWidth: 480
        onDismissed: {}
        Repeater {
            model: conflict.c ? [
                { k: "Já existe", s: conflict.c.dstSize, t: conflict.c.dstMtime, newer: conflict.c.dstMtime > conflict.c.srcMtime },
                { k: conflict.c.isDir ? "Pasta nova" : "Novo", s: conflict.c.srcSize, t: conflict.c.srcMtime, newer: conflict.c.srcMtime > conflict.c.dstMtime }
            ] : []
            delegate: Rectangle {
                required property var modelData
                width: parent.width; height: 52; radius: Theme.radius
                color: Theme.fill
                FileIcon {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    size: 32
                    name: conflict.c ? Helper.base(conflict.c.dst) : ""
                    path: conflict.c ? conflict.c.dst : ""
                    dir: conflict.c ? conflict.c.isDir : false
                }
                Column {
                    x: 54; anchors.verticalCenter: parent.verticalCenter
                    Txt { text: modelData.k + (modelData.newer ? " · mais novo" : ""); font.weight: Font.Medium }
                    Txt { text: (conflict.c && conflict.c.isDir ? "" : U.size(modelData.s) + " · ") + U.full(modelData.t * 1000); color: Theme.muted; font.pixelSize: 12 }
                }
            }
        }
        Check { id: allBox; text: "Fazer o mesmo nos próximos conflitos" }
        Txt { width: parent.width; text: "Ao substituir, o que já existe vai para a lixeira."; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
        buttons: [
            Btn { text: "Cancelar"; kind: "ghost"; onClicked: { const cc = conflict.c; conflict.c = null; conflict.queue = conflict.queue.filter(x => !cc || x.job !== cc.job); if (cc) { Helper.resolve(cc.job, "skip", true); Helper.cancelJob(cc.job) } conflict.next() } },
            Btn { text: "Pular"; onClicked: conflict.answer("skip") },
            Btn { text: "Manter os dois"; onClicked: conflict.answer("keep") },
            Btn { text: "Substituir"; kind: "accent"; onClicked: conflict.answer("replace") }
        ]
    }

    // matiz livre da pasta: claridade e saturacao vem do tema (nada berrante nem ilegivel); guarda so o matiz
    Modal {
        id: huePick
        property var rows: []
        property real hue: 210
        function show(rs: var, cur: string): void {
            rows = rs
            const h = Art.hueOf(cur)
            hue = h >= 0 ? h : Math.max(0, Theme.accent.hslHue) * 360
            title = "Cor da pasta"
            subtitle = rs.length === 1 ? "“" + rs[0].name + "”" : rs.length + " pastas"
            open()
        }
        cardWidth: 400
        onDismissed: close()
        FileIcon { x: Math.round((parent.width - width) / 2); size: 88; dir: true; name: ""; path: ""; tint: "h:" + Math.round(huePick.hue) }
        Item {
            width: parent.width
            height: 30
            Rectangle {
                id: hueBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 14
                radius: 7
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Art.tintOf("h:0") }
                    GradientStop { position: 1 / 6; color: Art.tintOf("h:60") }
                    GradientStop { position: 2 / 6; color: Art.tintOf("h:120") }
                    GradientStop { position: 3 / 6; color: Art.tintOf("h:180") }
                    GradientStop { position: 4 / 6; color: Art.tintOf("h:240") }
                    GradientStop { position: 5 / 6; color: Art.tintOf("h:300") }
                    GradientStop { position: 1; color: Art.tintOf("h:359") }
                }
            }
            Rectangle {
                x: huePick.hue / 360 * hueBar.width - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24; radius: 12
                color: Art.tintOf("h:" + Math.round(huePick.hue))
                border.width: 3
                border.color: Theme.text
            }
            MouseArea {
                anchors.fill: parent
                preventStealing: true
                function at(x: real): void { huePick.hue = Math.max(0, Math.min(359, x / width * 360)) }
                onPressed: m => at(m.x)
                onPositionChanged: m => at(m.x)
            }
        }
        buttons: [
            Btn { text: "Cancelar"; kind: "ghost"; onClicked: huePick.close() },
            Btn { text: "Aplicar"; kind: "accent"; onClicked: { huePick.close(); win.setColor(huePick.rows, "h:" + Math.round(huePick.hue)) } }
        ]
    }

    // dica do botao sob o mouse (depois de 600 ms)
    Rectangle {
        id: tip
        z: 70
        readonly property Item t: Tips.target && Tips.target.Window.window === tip.Window.window ? Tips.target : null
        property bool late: false
        onTChanged: { late = false; if (t) tipT.restart() }
        Timer { id: tipT; interval: 600; onTriggered: tip.late = true }
        visible: t !== null && late && Tips.text !== ""
        readonly property point p: t ? t.mapToItem(win.contentItem, t.width / 2, t.height) : Qt.point(0, 0)
        x: Math.max(6, Math.min(p.x - width / 2, win.width - width - 6))
        y: p.y + 6
        width: tipTxt.implicitWidth + 18
        height: 26
        radius: 8
        color: Theme.cardHi
        border.width: 1
        border.color: Theme.line
        Txt { id: tipTxt; anchors.centerIn: parent; text: Tips.text; font.pixelSize: 12 }
    }
}
