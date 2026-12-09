// Vista dos arquivos (grade ou lista) de uma pasta, da busca recursiva ou da lixeira.
// Desempenho: FolderListModel (thread e vigia de pasta proprios) + SortFilterProxyModel (filtro, pastas primeiro, ordem
// natural) sem recriar modelo a cada tecla; delegates sem MouseArea (um so por cima da vista); selecao num mapa por
// caminho com contador de revisao; retangulo de selecao por aritmetica de linha/coluna; miniaturas so dos itens
// visiveis, pedidas depois que a rolagem para (Helper.want).
import QtQuick
import QtQuick.Controls
import QtQml.Models
import Qt.labs.folderlistmodel
import "util.js" as U

FocusScope {
    id: br
    readonly property Item me: br   // os delegates recebem a vista por aqui (dentro deles "br" e a propriedade deles)
    property string path
    property string filter: ""
    property bool deep: false                 // busca recursiva (Enter na busca)
    readonly property string mode: path === "trash:" ? "trash" : (deep && filter !== "" ? "search" : "folder")
    property string viewMode: "grid"          // grid | list | compact (a janela lembra por pasta)
    property string sortKey: "name"           // name | time | size | type
    property bool rev: false
    readonly property bool grid: viewMode === "grid"
    property real topInset: 0   // a barra de vidro flutua por cima: o conteudo comeca abaixo dela e rola por baixo
    readonly property bool compact: viewMode === "compact"
    readonly property int rowH: compact ? 28 : 40
    signal sortBy(string key)
    readonly property Item view: loader.item
    readonly property int count: view ? view.count : 0
    readonly property bool loading: mode === "folder" ? fm.status === FolderListModel.Loading : (mode === "search" ? searching : false)
    property bool searching: false
    property var sel: ({})                    // caminho -> {path, name, dir, size, uri, orig}
    property int selRev: 0
    property int anchor: -1
    property int hoverIdx: -1
    property int dropIdx: -1
    property string pendingSelect: ""         // caminho criado agora: seleciona (e renomeia) quando aparecer
    property bool pendingRename: false
    signal activate(var rows)
    signal menuAt(var rows, real x, real y)
    signal renameAt(int index)
    signal preview
    signal aside(var rows)                    // clique do meio: pasta em aba nova
    readonly property Item dragItem: dragProxy // quem solta (as abas) sabe se o arraste saiu daqui

    readonly property var selRows: { selRev; return Object.keys(sel).map(k => sel[k]) }
    readonly property string selectionSummary: {
        const n = selRows.length
        if (!n) return Helper.plural(count, "item", "itens")
        let dirs = 0, bytes = 0, known = true
        for (const r of selRows) {
            if (r.dir) dirs++
            else if (r.size >= 0) bytes += r.size
            else known = false
        }
        if (dirs === n) return Helper.plural(n, "pasta selecionada", "pastas selecionadas")
        if (dirs) return Helper.plural(n, "item selecionado", "itens selecionados")
        return Helper.plural(n, "arquivo selecionado", "arquivos selecionados") + (known ? " · " + U.size(bytes) : "")
    }

    // ---------- modelos ----------
    FolderListModel {
        id: fm
        folder: br.mode === "folder" && br.path !== "" ? Places.toUri(br.path) : ""
        showHidden: Prefs.hidden
        showDirsFirst: false
        showDotAndDotDot: false
        sortField: FolderListModel.Unsorted
    }
    readonly property var rx: {
        const w = filter.trim().toLowerCase().split(/\s+/).filter(x => x !== "")
        return new RegExp("^" + w.map(x => "(?=.*" + x.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")").join(""), "i")
    }
    SortFilterProxyModel {
        id: px
        model: fm
        filters: [RegExpFilter { roleName: "fileName"; regExp: br.rx; enabled: br.filter.trim() !== "" }]
        sorters: [
            RoleSorter { roleName: "fileIsDir"; sortOrder: Qt.DescendingOrder; priority: 0 },
            RoleSorter {
                roleName: br.sortKey === "size" ? "fileSize" : "fileModified"
                enabled: br.sortKey === "time" || br.sortKey === "size"
                sortOrder: br.rev ? Qt.AscendingOrder : Qt.DescendingOrder     // mais novo / maior primeiro
                priority: 1
            },
            StringSorter { roleName: "fileSuffix"; enabled: br.sortKey === "type"; caseSensitivity: Qt.CaseInsensitive; sortOrder: br.rev ? Qt.DescendingOrder : Qt.AscendingOrder; priority: 1 },
            StringSorter {
                roleName: "fileName"; numericMode: true; caseSensitivity: Qt.CaseInsensitive; priority: 2
                sortOrder: br.sortKey === "name" && br.rev ? Qt.DescendingOrder : Qt.AscendingOrder
            }
        ]
    }
    ListModel { id: found }
    ListModel { id: trashM }
    readonly property var model: mode === "folder" ? px : (mode === "search" ? found : trashM)

    function rowAt(i: int): var {
        if (i < 0 || i >= count) return null
        if (mode === "folder") {
            const r = px.mapToSource(px.index(i, 0)).row
            return { path: fm.get(r, "filePath"), name: fm.get(r, "fileName"), dir: fm.get(r, "fileIsDir"), size: fm.get(r, "fileSize") }
        }
        const o = (mode === "search" ? found : trashM).get(i)
        return { path: o.filePath, name: o.fileName, dir: o.fileIsDir, size: o.fileSize, uri: o.uri ?? "", orig: o.orig ?? "" }
    }
    function roleAt(i: int, role: string): var {
        if (mode === "folder") return fm.get(px.mapToSource(px.index(i, 0)).row, role)
        return (mode === "search" ? found : trashM).get(i)[role]
    }
    // Um caminho na pasta usa o indice nativo. Em lote, percorre a vista uma vez na ordem exibida.
    function visitPaths(paths, visit) {
        if (!paths.length || !count) return
        if (mode === "folder" && paths.length === 1) {
            const p = paths[0], src = fm.indexOf(Places.toUri(p))
            // No Qt 6.12, indexOf pode achar o mesmo nome em outra pasta. Confira o caminho completo.
            if (src >= 0 && fm.get(src, "filePath") === p) {
                const i = px.mapFromSource(fm.index(src, 0)).row
                if (i >= 0 && i < count) visit(p, i)
            }
            return
        }
        const wanted = new Set(paths)
        for (let i = 0; i < count; i++) {
            const p = roleAt(i, "filePath")
            if (wanted.delete(p)) { visit(p, i); if (!wanted.size) break }
        }
    }

    // busca recursiva (ajudante, em lotes); uma nova cancela a anterior
    property int searchId: 0
    Timer { id: searchT; interval: 250; onTriggered: br.runSearch() }
    onModeChanged: {
        searchT.stop()
        clearSel()
        if (mode === "search") Qt.callLater(br.runSearch)
        else if (searchId) { Helper.cancelReq(searchId); searchId = 0; searching = false }
        if (mode === "trash") loadTrash()
    }
    onFilterChanged: if (mode === "search") searchT.restart()
    onPathChanged: { clearSel(); anchor = -1; if (view) view.currentIndex = -1; loadColors() }
    function runSearch(): void {
        if (mode !== "search") return
        searchT.stop()
        if (searchId) Helper.cancelReq(searchId)
        found.clear()
        searching = true
        searchId = Helper.req("search", { root: path, q: filter.trim(), hidden: Prefs.hidden, max: 2000 }, null)
    }
    Connections {
        target: Helper
        function onFound(id, items, done) {
            if (id !== br.searchId) return
            for (const it of items) found.append({ fileName: it.name, filePath: it.path, fileIsDir: it.isDir, fileSize: it.size, fileModified: it.mtime * 1000, fileSuffix: Mime.suffix(it.name), where: it.path.substring(br.path.length + 1, it.path.length - it.name.length - 1) })
            if (done) br.searching = false
        }
    }
    // lixeira: lista do ajudante (nome, local original, data); recarrega quando a pasta da lixeira muda
    FolderListModel { id: trashWatch; folder: br.mode === "trash" ? Places.toUri(Places.trashDir) : ""; showHidden: true; onCountChanged: if (br.mode === "trash") trashT.restart() }
    Timer { id: trashT; interval: 120; onTriggered: br.loadTrash() }
    function loadTrash(): void {
        Helper.req("trashlist", {}, r => {
            trashM.clear()
            for (const it of (r.items || []).sort((a, b) => b.date - a.date))
                trashM.append({ fileName: it.name, filePath: Places.trashDir + "/" + it.name, fileIsDir: it.isDir, fileSize: it.size, fileModified: it.date * 1000, fileSuffix: Mime.suffix(it.name), uri: it.uri, orig: it.orig })
        })
    }

    // cores de pasta da pasta aberta (metadados do gio, lidos pelo ajudante em lote a cada pasta)
    property var colors: ({})
    function loadColors(): void {
        const p = path
        if (mode !== "folder" || p === "") { colors = ({}); return }
        Helper.req("colors", { dir: p }, r => { if (br.path === p) br.colors = r.colors || ({}) })
    }

    // So pastas visiveis mantem o indice de permissoes. Duas vistas da mesma pasta usam o mesmo timer.
    readonly property string execDir: mode === "folder" && path ? (path.replace(/\/+$/, "") || "/") : ""
    property var execIndex: null
    onExecDirChanged: {
        if (execIndex) Mime.closeFolder(execIndex, br)
        execIndex = execDir ? Mime.openFolder(execDir, br) : null
        observeExecs()
    }
    Component.onDestruction: if (execIndex) Mime.closeFolder(execIndex, br)
    function observeExecs(): void {
        if (execIndex && execIndex.views[0] === br && fm.status === FolderListModel.Ready) execIndex.restart()
    }
    Connections {
        target: fm
        function onCountChanged() { br.observeExecs() }
        function onStatusChanged() { br.observeExecs() }
    }

    // ---------- selecao ----------
    function isSel(p: string): bool { return sel[p] !== undefined }
    function cancelExpectation(): void { pendingSelect = ""; pendingRename = false }
    function clearSel(): void { cancelExpectation(); sel = ({}); selRev++ }
    function selectOnly(i: int): void { cancelExpectation(); const r = rowAt(i); const s = {}; if (r) s[r.path] = r; sel = s; selRev++ }
    function toggle(i: int): void { cancelExpectation(); const r = rowAt(i); if (!r) return; if (sel[r.path]) delete sel[r.path]; else sel[r.path] = r; selRev++ }
    function range(a: int, b: int, add: bool): void {
        cancelExpectation()
        const s = add ? Object.assign({}, sel) : {}
        for (let i = Math.min(a, b); i <= Math.max(a, b); i++) { const r = rowAt(i); if (r) s[r.path] = r }
        sel = s; selRev++
    }
    function selectAll(): void { range(0, count - 1, false) }
    function selectPaths(ps: var): void {
        cancelExpectation()
        const s = {}
        let last = -1
        visitPaths(ps, (p, i) => { s[p] = rowAt(i); last = i })
        sel = s; selRev++
        if (last >= 0) setCurrent(last)
    }
    function clickAt(i: int, mods: int): void {
        if (i < 0) { if (!(mods & (Qt.ControlModifier | Qt.ShiftModifier))) clearSel(); return }
        if ((mods & Qt.ShiftModifier) && anchor >= 0) range(anchor, i, mods & Qt.ControlModifier)
        else if (mods & Qt.ControlModifier) { toggle(i); anchor = i }
        else { selectOnly(i); anchor = i }
        setCurrent(i)
    }
    function setCurrent(i: int): void { if (!view) return; view.currentIndex = i; if (i >= 0) view.positionViewAtIndex(i, grid ? GridView.Contain : ListView.Contain) }
    // tira da selecao o que sumiu (lixeira, mover) e seleciona o item recem-criado
    function pruneSelection(): void {
        const paths = Object.keys(sel)
        if (pendingSelect !== "") paths.push(pendingSelect)
        if (!paths.length) return

        const missing = new Set(paths)
        let pendingIndex = -1
        visitPaths(paths, (p, i) => {
            missing.delete(p)
            if (p === pendingSelect) pendingIndex = i
        })
        let changed = false
        for (const p of missing) if (isSel(p)) { delete sel[p]; changed = true }
        if (changed) selRev++
        if (pendingIndex < 0) return
        const rename = pendingRename
        selectOnly(pendingIndex); anchor = pendingIndex; setCurrent(pendingIndex)
        if (rename) renameAt(pendingIndex)
    }
    Timer { id: pruneT; interval: 120; onTriggered: br.pruneSelection() }
    onCountChanged: if (pendingSelect !== "" || selRows.length) pruneT.restart()
    function expect(p: string, ren: bool): void { pendingSelect = p; pendingRename = ren; pruneT.restart() }
    // aba que volta: a selecao e a rolagem de quando saiu, assim que a pasta carregar
    property var pendingState: null
    function restoreState(s: var): void { cancelExpectation(); pendingState = s; restoreT.restart() }
    Timer { id: restoreT; interval: 50; onTriggered: br.applyState() }
    onLoadingChanged: if (!loading && pendingState) restoreT.restart()
    function applyState(): void {
        const s = pendingState
        if (!s || loading || !view) return
        pendingState = null
        if (s.sel.length) selectPaths(s.sel); else clearSel()
        view.forceLayout()
        view.contentY = Math.max(view.originY - view.topMargin, Math.min(s.y, view.originY + view.contentHeight - view.height + view.bottomMargin))
    }

    // ---------- teclado (as teclas globais ficam em FilesWindow) ----------
    property string typed: ""
    Timer { id: typedT; interval: 1000; onTriggered: br.typed = "" }
    function step(dx: int, dy: int, shift: bool): void {
        if (!view || count === 0) return
        const cols = grid ? view.cols : 1
        let i = view.currentIndex < 0 ? 0 : view.currentIndex + dx + dy * cols
        i = Math.max(0, Math.min(count - 1, i))
        if (shift && anchor >= 0) range(anchor, i, false)
        else { selectOnly(i); anchor = i }
        setCurrent(i)
    }
    function pageRows(): int { return view ? Math.max(1, Math.floor(view.height / (grid ? view.cellHeight : rowH))) : 1 }
    // contorno do item atual so depois de usar o teclado (como :focus-visible): com o mouse, clicar e desmarcar deixava o
    // contorno no item
    property bool kbd: false
    Keys.onPressed: e => {
        kbd = true
        const shift = e.modifiers & Qt.ShiftModifier, ctrl = e.modifiers & Qt.ControlModifier
        switch (e.key) {
        case Qt.Key_Left: if (grid) step(-1, 0, shift); e.accepted = true; return
        case Qt.Key_Right: if (grid) step(1, 0, shift); e.accepted = true; return
        case Qt.Key_Up: step(0, -1, shift); e.accepted = true; return
        case Qt.Key_Down: step(0, 1, shift); e.accepted = true; return
        case Qt.Key_PageUp: step(0, -pageRows(), shift); e.accepted = true; return
        case Qt.Key_PageDown: step(0, pageRows(), shift); e.accepted = true; return
        case Qt.Key_Home: step(-count, 0, shift); e.accepted = true; return
        case Qt.Key_End: step(count, 0, shift); e.accepted = true; return
        case Qt.Key_Return:
        case Qt.Key_Enter: if (selRows.length) activate(selRows); e.accepted = true; return
        case Qt.Key_Space: if (typed === "") { preview(); e.accepted = true; return } break
        case Qt.Key_F2: if (view && view.currentIndex >= 0) renameAt(view.currentIndex); e.accepted = true; return
        case Qt.Key_Escape: if (selRows.length) { clearSel(); e.accepted = true; return } break
        case Qt.Key_Menu: menuAt(selRows, width / 2, height / 3); e.accepted = true; return
        }
        if (ctrl && e.key === Qt.Key_A) { selectAll(); e.accepted = true; return }
        // digitar salta para o nome (prefixo vale por 1 s; DMS/Thunar)
        if (!ctrl && !(e.modifiers & Qt.AltModifier) && e.text.length === 1 && e.text >= " ") {
            typed += e.text.toLowerCase()
            typedT.restart()
            for (let i = 0; i < count; i++) if (roleAt(i, "fileName").toLowerCase().startsWith(typed)) { selectOnly(i); anchor = i; setCurrent(i); break }
            e.accepted = true
        }
    }

    // ---------- cabecalho da lista ----------
    readonly property bool wide: width > 720
    Item {
        id: head
        visible: !br.grid
        y: br.topInset
        width: parent.width
        height: visible ? 34 : 0
        Row {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            HeadCell { width: parent.width - dateW.width - sizeW.width - (br.wide ? typeW.width : 0); key: "name"; label: "Nome" }
            HeadCell { id: dateW; width: 170; key: "time"; label: br.mode === "trash" ? "Excluído" : "Modificado" }
            HeadCell { id: sizeW; width: 96; key: "size"; label: "Tamanho"; alignRight: true }
            HeadCell { id: typeW; visible: br.wide; width: 150; key: "type"; label: br.mode === "trash" ? "Local original" : br.mode === "search" ? "Local" : "Tipo"; sortable: br.mode === "folder" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
    }
    component HeadCell: Item {
        id: hc
        property string key
        property string label
        property bool alignRight: false
        property bool sortable: br.mode === "folder"
        height: parent.height
        readonly property bool on: br.sortKey === key && sortable
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: hc.alignRight ? parent.right : undefined
            anchors.rightMargin: 8
            x: hc.alignRight ? 0 : 30
            spacing: 4
            Txt { text: hc.label; font.pixelSize: 12; font.weight: hc.on ? Font.DemiBold : Font.Medium; color: hc.on ? Theme.text : Theme.muted }
            Glyph { visible: hc.on; name: br.rev ? "chevUp" : "chevDown"; size: 14; color: Theme.muted }
        }
        MouseArea {
            anchors.fill: parent
            enabled: hc.sortable
            cursorShape: hc.sortable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: br.sortBy(hc.key)
        }
    }

    // ---------- vistas ----------
    Loader {
        id: loader
        anchors { fill: parent; topMargin: br.grid ? 0 : head.y + head.height }
        sourceComponent: br.grid ? gridC : listC
        onLoaded: br.hoverIdx = -1
    }
    Component {
        id: gridC
        GridView {
            id: gv
            pixelAligned: true   // rolagem em pixel inteiro: icones sem meio pixel (borrados)
            readonly property int pad: 10
            readonly property int cols: Math.max(1, Math.floor((width - pad * 2) / (Prefs.icon + 46)))
            leftMargin: pad; rightMargin: pad; topMargin: 6 + br.topInset; bottomMargin: 10
            cellWidth: Math.floor((width - pad * 2) / cols)
            cellHeight: Prefs.icon + 64
            model: br.model
            cacheBuffer: Math.max(0, height)
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            currentIndex: -1
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            ScrollBar.vertical: Bar {}
            delegate: Cell { br: me }
        }
    }
    Component {
        id: listC
        ListView {
            id: lv
            pixelAligned: true   // rolagem em pixel inteiro: icones sem meio pixel (borrados)
            readonly property int cols: 1
            topMargin: 4; bottomMargin: 10
            model: br.model
            cacheBuffer: Math.max(0, height)
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            currentIndex: -1
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            ScrollBar.vertical: Bar {}
            delegate: Line { br: me }
        }
    }
    // barra de rolagem: a vista sempre que ha mais do que cabe (so durante a rolagem, fina e no tom do preenchimento, sumia no vidro);
    // parada fica apagada, ao rolar ou passar o mouse acende e engrossa. Comeca abaixo da barra de ferramentas que flutua por cima
    component Bar: ScrollBar {
        id: sb
        policy: ScrollBar.AsNeeded
        minimumSize: 0.06
        topPadding: br.topInset + 4
        bottomPadding: 4
        contentItem: Rectangle {
            implicitWidth: sb.hovered || sb.pressed ? 9 : 6
            radius: width / 2
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, sb.pressed ? 0.55 : sb.hovered ? 0.45 : 0.32)
            opacity: sb.size < 1 ? (sb.active || sb.hovered ? 1 : 0.6) : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on implicitWidth { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        background: Item {}
    }

    // vazio
    Column {
        anchors.centerIn: loader
        visible: br.count === 0 && !br.loading
        spacing: 10
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; name: br.mode === "trash" ? "trashOut" : br.filter !== "" ? "search" : "folderOpen"; size: 44; color: Theme.muted; opacity: 0.6 }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: br.mode === "trash" ? "A lixeira está vazia" : br.filter !== "" ? "Nada encontrado" : "Pasta vazia"
            color: Theme.muted
            font.pixelSize: 15
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: br.filter !== "" && br.mode === "folder"
            text: "Enter busca também nas subpastas"
            color: Theme.muted
            font.pixelSize: 12
            opacity: 0.8
        }
    }

    // ---------- mouse: um so MouseArea por cima da vista ----------
    Item {
        id: dragProxy
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.CopyAction
    }
    Rectangle {
        id: band
        visible: false
        color: Theme.tint(0.14)
        border.width: 1
        border.color: Theme.tint(0.6)
        radius: 4
        z: 2
    }
    MouseArea {
        id: ma
        anchors.fill: loader
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        hoverEnabled: true
        preventStealing: true
        drag.threshold: 8
        property int pressIdx: -1
        property bool soloOnRelease: false
        property bool banding: false
        property real bx: 0
        property real by: 0          // inicio do retangulo, em coordenadas do conteudo
        property real lastX: 0
        property real lastY: 0
        property var base: ({})
        function idx(x: real, y: real): int { return br.view ? br.view.indexAt(x + br.view.contentX, y + br.view.contentY) : -1 }
        onPressed: m => {
            br.forceActiveFocus()
            br.kbd = false
            const i = idx(m.x, m.y)
            pressIdx = i
            soloOnRelease = false
            drag.target = null
            if (m.button === Qt.RightButton) {
                if (i >= 0 && !br.isSel(br.roleAt(i, "filePath"))) br.clickAt(i, 0)
                if (i < 0) br.clearSel()
                br.menuAt(i >= 0 ? br.selRows : [], m.x, m.y + loader.y)
                return
            }
            if (m.button === Qt.MiddleButton) {
                if (i >= 0) { br.selectOnly(i); br.aside(br.selRows) }
                return
            }
            if (i >= 0) {
                const p = br.roleAt(i, "filePath")
                if (br.isSel(p) && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) soloOnRelease = true
                else br.clickAt(i, m.modifiers)
                // arrastar para outro app ou para uma pasta (text/uri-list)
                if (br.isSel(p) && br.mode !== "trash") {
                    dragProxy.Drag.mimeData = { "text/uri-list": br.selRows.map(r => Places.toUri(r.path)).join("\r\n") }
                    dragProxy.Drag.imageSource = Mime.icon(br.sel[p].name, br.sel[p].dir, p)
                    drag.target = dragProxy
                }
            } else {
                if (!(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) br.clearSel()
                base = Object.assign({}, br.sel)
                banding = true
                bx = m.x + br.view.contentX
                by = m.y + br.view.contentY
                lastX = m.x; lastY = m.y
            }
        }
        onPositionChanged: m => {
            if (!pressed) { br.hoverIdx = idx(m.x, m.y); return }
            if (banding) { lastX = m.x; lastY = m.y; updateBand(); scrollT.running = m.y < 24 || m.y > height - 24 }
            else if (drag.active) soloOnRelease = false
        }
        onReleased: m => {
            if (soloOnRelease && !drag.active) { br.selectOnly(pressIdx); br.anchor = pressIdx; br.setCurrent(pressIdx) }
            banding = false; band.visible = false; scrollT.running = false
            drag.target = null
        }
        onExited: br.hoverIdx = -1
        onDoubleClicked: m => { const i = idx(m.x, m.y); if (i >= 0 && m.button === Qt.LeftButton) { br.selectOnly(i); br.activate(br.selRows) } }
        onWheel: w => {
            if (w.modifiers & Qt.ControlModifier) { Prefs.zoom = Math.max(0, Math.min(Prefs.sizes.length - 1, Prefs.zoom + (w.angleDelta.y > 0 ? 1 : -1))); w.accepted = true }
            else w.accepted = false
        }
        // retangulo: indices por linha/coluna (sem percorrer os itens)
        function updateBand(): void {
            const v = br.view
            const cx = lastX + v.contentX, cy = lastY + v.contentY
            const x0 = Math.min(bx, cx), x1 = Math.max(bx, cx), y0 = Math.min(by, cy), y1 = Math.max(by, cy)
            band.x = x0 - v.contentX; band.y = y0 - v.contentY + loader.y
            band.width = x1 - x0; band.height = y1 - y0
            band.visible = band.width > 3 || band.height > 3
            const s = Object.assign({}, base)
            if (br.grid) {
                const cw = v.cellWidth, ch = v.cellHeight
                const c0 = Math.max(0, Math.floor(x0 / cw)), c1 = Math.min(v.cols - 1, Math.floor(x1 / cw))
                const r0 = Math.max(0, Math.floor(y0 / ch)), r1 = Math.floor(y1 / ch)
                for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) { const i = r * v.cols + c; if (i < br.count) { const row = br.rowAt(i); s[row.path] = row } }
            } else {
                const r0 = Math.max(0, Math.floor(y0 / br.rowH)), r1 = Math.min(br.count - 1, Math.floor(y1 / br.rowH))
                for (let i = r0; i <= r1; i++) { const row = br.rowAt(i); s[row.path] = row }
            }
            br.sel = s; br.selRev++
        }
        Timer {
            id: scrollT
            interval: 16
            repeat: true
            onTriggered: {
                const v = br.view, d = ma.lastY < 24 ? -(24 - ma.lastY) : (ma.lastY - (ma.height - 24))
                v.contentY = Math.max(v.originY - v.topMargin, Math.min(v.contentY + d * 0.6, v.originY + v.contentHeight - v.height + v.bottomMargin))
                ma.updateBand()
            }
        }
    }
    Binding { target: dragProxy.Drag; property: "active"; value: ma.drag.active }

    // soltar aqui (de outro app ou de dentro): na pasta sob o mouse, ou na pasta aberta
    DropArea {
        anchors.fill: loader
        onEntered: d => { if (!d.hasUrls || br.mode !== "folder") d.accepted = false }
        onPositionChanged: d => {
            const i = ma.idx(d.x, d.y)
            br.dropIdx = i >= 0 && br.roleAt(i, "fileIsDir") && !br.isSel(br.roleAt(i, "filePath")) ? i : -1
        }
        onExited: br.dropIdx = -1
        onDropped: d => {
            const target = br.dropIdx >= 0 ? br.rowAt(br.dropIdx).path : br.path
            br.dropIdx = -1
            const paths = d.urls.map(u => u.toString()).filter(u => u.startsWith("file://")).map(u => Places.fromUri(u)).filter(p => p !== "" && p !== target)
            if (!paths.length) return
            const inside = d.source === dragProxy
            const move = inside ? d.proposedAction !== Qt.CopyAction : d.proposedAction === Qt.MoveAction
            if (move && paths.every(p => Helper.parent(p) === target)) return
            Helper.transfer(paths, target, move, null)
            d.acceptProposedAction()
        }
    }
}
