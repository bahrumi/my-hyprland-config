// Controle do wallpaper: lista de imagens da pasta, wallpaper atual, proximo/aleatorio e troca automatica.
// O desenho (e as transicoes) fica em WallpaperWindow.qml; o seletor, em WallpaperPicker.qml.
pragma Singleton

import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel
import QtQuick
import qs.config
import qs.services

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: Xdg.resolve(Settings.wpDir)
    property var files: []   // [{ path, name }] imagens (e videos) da pasta que esta sendo vista
    property var baseFiles: []   // imagens da pasta de wallpapers das configuracoes (proximo/aleatorio/troca automatica usam esta, nao a pasta vista no seletor)
    property var dirs: []    // subpastas da pasta vista (so o seletor mostra)
    property string browse: ""   // pasta vista no seletor ("" = a pasta de wallpapers das configuracoes); volta ao fechar o seletor
    property string filter: ""   // filtro por nome no seletor
    readonly property string viewDir: browse !== "" ? browse : dir
    readonly property var entries: {
        const w = norm(filter).trim().split(/\s+/).filter(x => x)
        if (!w.length) return dirs.concat(files)
        return files.filter(f => { const n = norm(f.name); return w.every(x => n.includes(x)) })
    }
    function norm(t) { return String(t).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }
    function enter(p) { filter = ""; browse = p }
    function up() { if (viewDir.length > 1) { filter = ""; browse = viewDir.replace(/\/[^/]*\/?$/, "") || "/" } }
    function reset() { filter = ""; browse = "" }
    Connections { target: Settings; function onWpPickerOpenChanged() { if (!Settings.wpPickerOpen) root.reset() } }

    readonly property string current: Settings.wallpaper !== "" ? Settings.wallpaper : (baseFiles.length ? baseFiles[0].path : "")
    // ---- videos (mp4, webm, mkv, mov): o primeiro quadro vira um jpg em ~/.cache/quickshell-mine/vidframe (transicoes,
    // paleta de cores, miniaturas e tudo o que precisa de imagem usam esse quadro) ----
    readonly property var videoExt: ["mp4", "webm", "mkv", "mov", "m4v"]
    function isVideo(p) { return !!p && videoExt.indexOf(String(p).split(".").pop().toLowerCase()) >= 0 }
    property bool videoPaused: false   // pausado na mao (botao rapido "Wallpaper animado"; nao e salvo)
    readonly property string frameDir: home + "/.cache/quickshell-mine/vidframe"
    function hash(s) { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) } return (h >>> 0).toString(16) }
    function framePath(p) { return frameDir + "/" + hash(p) + ".jpg" }
    property var frames: ({})        // video -> true quando o quadro existe
    property var frameQueue: []
    property var frameFail: ({})     // video -> true quando o ffmpeg falhou
    function stillOf(p) {
        if (!isVideo(p)) return p
        if (frames[p]) return framePath(p)
        if (frameQueue.indexOf(p) < 0 && !frameFail[p]) Qt.callLater(() => root.enqueue(p))   // fora do binding que perguntou
        return ""
    }
    function stillUrl(p) { const s = stillOf(p); return s ? "file://" + s : "" }
    // ---- miniaturas (cobrem 480x270, jpg) em ~/.cache/quickshell-mine/thumbs: o seletor e as previas carregam o arquivo pequeno
    // (~1 ms) em vez de decodificar o original (4K: dezenas de ms cada; ao navegar os cartoes apareciam atrasados) ----
    readonly property string thumbDir: home + "/.cache/quickshell-mine/thumbs"
    function thumbPath(p) { return thumbDir + "/" + hash(p) + ".jpg" }
    property var thumbs: ({})        // arquivo -> true quando a miniatura existe e esta em dia
    function thumbUrl(p) { return p && thumbs[p] ? "file://" + thumbPath(p) : stillUrl(p) }
    function planThumbs() {
        if (thumbProc.running) { thumbProc.again = true; return }
        const todo = files.filter(f => f.path && !f.dir && !isVideo(f.path) && !thumbs[f.path]).map(f => f.path)
        if (!todo.length) return
        const args = []
        for (const p of todo) args.push(thumbPath(p), p)
        thumbProc.command = ["python3", "-I", Quickshell.shellPath("scripts/thumbs.py")].concat(args)
        thumbProc.running = true
    }
    Process {
        id: thumbProc
        property bool again: false
        property var got: ({})
        stdout: SplitParser { onRead: line => { if (line.startsWith("ok\t")) thumbProc.got[line.slice(3)] = true } }
        onExited: {
            if (Object.keys(got).length) root.thumbs = Object.assign({}, root.thumbs, got)
            got = ({})
            if (again) { again = false; Qt.callLater(root.planThumbs) }
        }
    }
    function enqueue(p) { if (frameQueue.indexOf(p) < 0 && !frames[p] && !frameFail[p]) { frameQueue = frameQueue.concat([p]); nextFrame() } }
    readonly property string still: stillOf(current)
    // O fundo fosco espera a primeira tela terminar a troca antes de atualizar a imagem.
    property string transTo: ""
    function nextFrame() {
        if (frameProc.running || !frameQueue.length) return
        const p = frameQueue[0]
        frameProc.target = p
        frameProc.command = ["sh", "-c", 'mkdir -p "$1" && { [ -s "$2" ] || ffmpeg -y -loglevel error -ss 0.3 -i "$3" -frames:v 1 -vf "scale=1920:-2" "$2"; }', "sh", frameDir, framePath(p), p]
        frameProc.running = true
    }
    Process {
        id: frameProc
        property string target: ""
        onExited: code => {
            if (code === 0) { const f = Object.assign({}, root.frames); f[target] = true; root.frames = f }
            else { const x = Object.assign({}, root.frameFail); x[target] = true; root.frameFail = x }   // sem ffmpeg ou arquivo ruim: nao tenta de novo
            root.frameQueue = root.frameQueue.filter(x => x !== target)
            Qt.callLater(root.nextFrame)
        }
    }
    readonly property var curve: Settings.animOf("wallpaper").curve
    readonly property int duration: Settings.wpTransMs > 0 ? Settings.wpTransMs : Settings.animOf("wallpaper").duration
    readonly property var shaderTransitions: ["dissolve", "pixelate", "ripple", "blinds", "swirl", "circlepit", "circleselect", "magic", "doom", "peel", "transition", "stripes", "crt", "glitch", "shatter"]
    readonly property var transitions: ["fade", "slide", "wipe", "circle", "zoom"].concat(shaderTransitions)

    // tipo de transicao a usar agora (resolve "random")
    function pickTransition(): string {
        const t = Settings.wpTransition
        return t === "random" ? transitions[Math.floor(Math.random() * transitions.length)] : t
    }

    // pre-carrega (decodifica) a proxima imagem provavel, para a transicao comecar sem atraso
    property bool peek: false          // wallpaper na frente de tudo (so para conferir; nao e salvo)
    property bool busy: false          // transicao de wallpaper em andamento (exportacoes do tema esperam ela acabar)
    property string pickerFocus: ""    // item destacado no seletor (se aberto)
    property string upcoming: ""
    // previa: com o seletor aberto, o wallpaper em destaque aparece na hora (so na janela do wallpaper; volta ao fechar)
    property string preview: ""
    // O carrossel usa miniaturas. So decodifica a imagem de tela inteira quando o foco assenta.
    property string preload: ""
    readonly property string wantedPreload: Settings.wpPickerOpen && pickerFocus && pickerFocus !== current ? pickerFocus : upcoming
    Timer {
        id: preloadTimer
        interval: 180
        onTriggered: if (!root.busy) root.preload = root.wantedPreload
    }
    onWantedPreloadChanged: preloadTimer.restart()
    onBusyChanged: { if (busy) preloadTimer.stop(); else preloadTimer.restart() }
    Timer {
        id: prevT
        interval: 380
        onTriggered: if (Settings.wpPreview && Settings.wpPickerOpen)
            root.preview = root.pickerFocus === root.current ? "" : root.pickerFocus
    }
    function schedulePreview() {
        if (Settings.wpPreview && Settings.wpPickerOpen && pickerFocus) prevT.restart()
        else { prevT.stop(); preview = "" }
    }
    onPickerFocusChanged: schedulePreview()
    Connections {
        target: Settings
        function onWpPickerOpenChanged() { root.schedulePreview() }
        function onWpPreviewChanged() { root.schedulePreview() }
    }
    function planNext(): void {
        if (baseFiles.length < 2) { upcoming = ""; return }
        if (Settings.wpShuffle) {
            let i
            do { i = Math.floor(Math.random() * baseFiles.length) } while (baseFiles[i].path === current)
            upcoming = baseFiles[i].path
        } else {
            upcoming = baseFiles[(indexOfCurrent() + 1) % baseFiles.length].path
        }
    }
    onCurrentChanged: planNext()
    onFilesChanged: planThumbs()
    onBaseFilesChanged: planNext()

    function set(path: string): void { if (path) Settings.wallpaper = path }
    function indexOfCurrent(): int {
        const i = baseFiles.findIndex(f => f.path === current)
        return i < 0 ? 0 : i
    }
    function step(d: int): void {
        if (!baseFiles.length) return
        set(baseFiles[(indexOfCurrent() + d + baseFiles.length) % baseFiles.length].path)
    }
    function random(): void {
        if (baseFiles.length < 2) return
        if (upcoming !== "" && upcoming !== current) { set(upcoming); return }
        let i
        do { i = Math.floor(Math.random() * baseFiles.length) } while (baseFiles[i].path === current)
        set(baseFiles[i].path)
    }

    // O FolderListModel pode avisar a contagem e depois Ready para a mesma pasta.
    // Reatribuir um array igual recria os cards do seletor e perde o foco durante a leitura.
    function samePaths(a, b) { return a.length === b.length && a.every((item, i) => item.path === b[i].path) }
    function refresh(): void {
        const out = [], d = []
        for (let i = 0; i < model.count; i++) {
            if (model.get(i, "fileIsDir")) d.push({ path: model.get(i, "filePath"), name: model.get(i, "fileName"), dir: true })
            else out.push({ path: model.get(i, "filePath"), name: model.get(i, "fileBaseName") })
        }
        if (Settings.wpSort === "manual") {
            const rank = new Map()
            for (const name of Settings.list(Settings.wpOrder)) {
                if (!rank.has(name)) rank.set(name, rank.size)
            }
            const order = f => rank.get(f.path.split("/").pop()) ?? rank.size
            out.sort((a, b) => order(a) - order(b))
        }
        if (!samePaths(dirs, d)) dirs = d
        if (!samePaths(files, out)) files = out
        if (browse === "" && !samePaths(baseFiles, out)) baseFiles = out
    }
    Connections { target: Settings; function onWpSortChanged() { root.refresh() } function onWpOrderChanged() { if (Settings.wpSort === "manual") root.refresh() } }
    // move o arquivo d posicoes na lista (so com ordem manual); grava a lista inteira da pasta vista
    function moveFile(path: string, d: int): void {
        const names = files.map(f => f.path.split("/").pop())
        const i = names.indexOf(path.split("/").pop()), j = i + d
        if (i < 0 || j < 0 || j >= names.length) return
        const t = names[i]; names[i] = names[j]; names[j] = t
        const rest = Settings.list(Settings.wpOrder).filter(n => names.indexOf(n) < 0)
        reorderTo = j
        Settings.wpOrder = names.concat(rest)
    }
    // excluir = lixeira (gio trash); sem gio nao apaga nada
    property int reorderTo: -1      // indice (em files) que o item movido passa a ter: o seletor segue o foco
    property string trashErr: ""
    property string delPath: ""     // arquivo esperando confirmacao de exclusao no seletor
    Connections { target: Settings; function onWpPickerOpenChanged() { root.delPath = "" } }
    function trash(path: string): void {
        if (!path) return
        if (path === current && baseFiles.length > 1) step(1)
        trashProc.command = ["sh", "-c", 'command -v gio >/dev/null || exit 3; gio trash -- "$1"', "sh", path]
        trashProc.running = true
    }
    Process { id: trashProc; onExited: code => { root.trashErr = code === 0 ? "" : (code === 3 ? "gio não encontrado (pacote glib2)" : "Não foi possível mover para a lixeira"); if (code !== 0) errT.restart() } }
    Timer { id: errT; interval: 3500; onTriggered: root.trashErr = "" }

    FolderListModel {
        id: model
        folder: "file://" + root.viewDir
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"].concat(Settings.wpVideos ? ["*.mp4", "*.webm", "*.mkv", "*.mov", "*.m4v", "*.MP4", "*.WEBM"] : [])
        showDirs: true
        showDirsFirst: true
        showDotAndDotDot: false
        sortField: Settings.wpSort === "time" ? FolderListModel.Time : (Settings.wpSort === "size" ? FolderListModel.Size : FolderListModel.Name)
        sortReversed: Settings.wpSortRev
        onCountChanged: root.refresh()
        onStatusChanged: if (status === FolderListModel.Ready) root.refresh()
    }

    // IPC: "wpctl pause" (pausa/retoma o video), "wpctl peek" (wallpaper na frente das janelas, para conferir), "wpctl preview <caminho>" (teste)
    IpcHandler {
        target: "wpctl"
        function pause(): bool { root.videoPaused = !root.videoPaused; return root.videoPaused }
        function peek(): bool { root.peek = !root.peek; return root.peek }
        function preview(path: string): void { root.preview = path }
    }

    // troca automatica
    Timer {
        interval: Math.max(1, Settings.wpInterval) * 60000
        running: Settings.wpInterval > 0 && root.baseFiles.length > 1
        repeat: true
        onTriggered: Settings.wpShuffle ? root.random() : root.step(1)   // random() usa o item ja pre-carregado
    }
}
