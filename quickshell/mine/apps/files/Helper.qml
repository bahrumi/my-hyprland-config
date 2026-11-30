// Ponte com o ajudante (helper.py: Python + Gio). Linhas JSON nos dois sentidos; o protocolo esta no topo do helper.py.
// Aqui ficam tambem o que vale para todas as janelas do processo: trabalhos em andamento (progresso), area de
// transferencia, pilha de desfazer, miniaturas e dispositivos.
// Seguranca: nada apaga de verdade fora da lixeira; substituir manda o destino antigo para a lixeira (desfazivel).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    readonly property string script: Qt.resolvedUrl("helper.py").toString().replace("file://", "")
    property int seq: 1
    property var cbs: ({})
    property var jobCbs: ({})
    property var devices: []
    property alias jobs: jobsM
    readonly property int busy: { jobsM.count; let n = 0; for (let i = 0; i < jobsM.count; i++) if (jobsM.get(i).state !== "done") n++; return n }
    signal conflict(var c)
    signal found(int id, var items, bool done)
    signal note(string text, bool undoable, bool bad)
    signal permissionsResult(string path, var result)
    function setPermissions(path: string, bits: int): void {
        req("chmod", { path: path, mode: bits }, r => root.permissionsResult(path, r))
    }
    signal resolved(int job)

    ListModel { id: jobsM }

    Process {
        id: proc
        command: ["python3", "-I", "-B", "-u", root.script]
        running: true
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handle(line) }
        stderr: SplitParser { onRead: line => console.warn("helper:", line) }
        // o que foi pedido antes do processo subir fica na fila (a escrita num processo que ainda nao comecou se perde)
        onStarted: { root.up = true; for (const l of root.outbox) proc.write(l); root.outbox = [] }
        onExited: (code, status) => {
            root.up = false
            console.warn("helper saiu com", code)
            root.cbs = ({}); root.flying = ({})
            for (let i = 0; i < jobsM.count; i++) if (jobsM.get(i).state !== "done") jobsM.setProperty(i, "state", "done")
            respawn.start()
        }
    }
    Timer { id: respawn; interval: 1000; onTriggered: proc.running = true }

    property bool up: false
    property var outbox: []
    function send(o: var): void { const l = JSON.stringify(o) + "\n"; if (up) proc.write(l); else outbox.push(l) }
    function req(op: string, args: var, cb: var): int {
        const id = seq++
        if (cb) cbs[id] = cb
        send(Object.assign({ op: op, id: id }, args || {}))
        return id
    }
    function cancelReq(id: int): void { delete cbs[id]; send({ op: "cancel", id: id }) }

    function handle(line: string): void {
        let m
        try { m = JSON.parse(line) } catch (e) { return }
        switch (m.ev) {
        case "reply": { const cb = cbs[m.id]; delete cbs[m.id]; if (cb) cb(m); break }
        case "thumb": thumbDone(m); break
        case "found": found(m.id, m.items || [], !!m.done); break
        case "devices": devices = m.list || []; break
        case "conflict": conflict(m); break
        case "job": jobEvent(m); break
        }
    }

    // ---------- trabalhos com progresso ----------
    function run(op: string, args: var, label: string, cb: var): int {
        const j = seq++
        jobsM.append({ job: j, op: op, label: label, state: "prep", done: 0, total: 0, files: 0, nfiles: 0, name: "", t0: Date.now(), tEnd: 0 })
        if (cb) jobCbs[j] = cb
        send(Object.assign({ op: op, job: j }, args))
        return j
    }
    function jobIndex(j: int): int { for (let i = 0; i < jobsM.count; i++) if (jobsM.get(i).job === j) return i; return -1 }
    function cancelJob(j: int): void { send({ op: "cancel", job: j }) }
    function resolve(j: int, action: string, all: bool): void { send({ op: "resolve", job: j, action: action, all: all }); resolved(j) }
    function jobEvent(m: var): void {
        const i = jobIndex(m.job)
        if (m.state === "done") {
            if (i >= 0) jobsM.set(i, { state: "done", tEnd: Date.now() })
            const cb = jobCbs[m.job]
            delete jobCbs[m.job]
            if (cb) cb(m)
            reap.start()
        } else if (i >= 0) {
            jobsM.set(i, { state: m.state, done: m.done ?? 0, total: m.total ?? 0, files: m.files ?? 0, nfiles: m.nfiles ?? 0, name: m.name ?? "" })
        }
    }
    // concluidos saem da lista 3 s depois (Nautilus)
    Timer {
        id: reap
        interval: 1000
        repeat: true
        onTriggered: {
            let left = false
            for (let i = jobsM.count - 1; i >= 0; i--) {
                const j = jobsM.get(i)
                if (j.state === "done" && Date.now() - j.tEnd > 3000) jobsM.remove(i)
                else if (j.state === "done") left = true
            }
            if (!left) stop()
        }
    }

    // ---------- operacoes (com desfazer e aviso) ----------
    function base(p: string): string { return p.substring(p.lastIndexOf("/") + 1) }
    function parent(p: string): string { const i = p.lastIndexOf("/"); return i > 0 ? p.substring(0, i) : "/" }
    function plural(n: int, one: string, many: string): string { return n + " " + (n === 1 ? one : many) }
    function errs(r: var): bool {
        const e = r.errors || []
        if (e.length) note(e.length === 1 ? (base(e[0].path) + ": " + e[0].msg) : (plural(e.length, "erro", "erros") + ". " + e[0].msg), false, true)
        return e.length > 0
    }
    property var undoStack: []
    property int undoRev: 0
    readonly property string undoLabel: { undoRev; return undoStack.length ? undoStack[undoStack.length - 1].label : "" }
    function pushUndo(u: var): void { undoStack.push(u); if (undoStack.length > 30) undoStack.shift(); undoRev++ }

    function transfer(paths: var, dest: string, move: bool, cb: var): void {
        if (!paths.length) return
        const what = paths.length === 1 ? ("“" + base(paths[0]) + "”") : plural(paths.length, "item", "itens")
        run(move ? "move" : "copy", { srcs: paths, dest: dest }, (move ? "Movendo " : "Copiando ") + what, r => {
            const n = move ? (r.moved || []).length : (r.created || []).length
            if (n) {
                pushUndo({ kind: move ? "move" : "copy", label: move ? "Desfazer mover" : "Desfazer copiar", created: r.created || [], moved: r.moved || [], replaced: r.replaced || [] })
                if (!errs(r)) note((move ? "Movido: " : "Copiado: ") + (n === 1 ? base((move ? r.moved[0][1] : r.created[0])) : plural(n, "item", "itens")), true, false)
            } else errs(r)
            if (cb) cb(r)
        })
    }
    function trash(paths: var, cb: var): void {
        if (!paths.length) return
        run("trash", { paths: paths }, "Movendo para a lixeira", r => {
            const t = r.trashed || []
            if (t.length) {
                pushUndo({ kind: "trash", label: "Desfazer lixeira", items: t })
                if (!errs(r)) note(t.length === 1 ? ("“" + base(t[0][0]) + "” foi para a lixeira") : (plural(t.length, "item foi", "itens foram") + " para a lixeira"), true, false)
            } else errs(r)
            if (cb) cb(r)
        })
    }
    function rename(path: string, name: string, cb: var): void {
        run("rename", { path: path, name: name }, "Renomeando", r => {
            const mv = r.moved || []
            if (mv.length) pushUndo({ kind: "rename", label: "Desfazer renomear", from: mv[0][0], to: mv[0][1] })
            errs(r)
            if (cb) cb(r)
        })
    }
    function create(dir: string, folder: bool, cb: var): void {
        run(folder ? "mkdir" : "touch", { dir: dir, name: folder ? "Nova pasta" : "Novo arquivo" }, folder ? "Nova pasta" : "Novo arquivo", r => {
            const c = r.created || []
            if (c.length) pushUndo({ kind: "create", label: folder ? "Desfazer nova pasta" : "Desfazer novo arquivo", paths: c })
            errs(r)
            if (cb) cb(r)
        })
    }
    function restore(items: var, cb: var): void {
        run("restore", { items: items }, "Restaurando", r => {
            if (!errs(r) && (r.restored || []).length) note(plural(r.restored.length, "item restaurado", "itens restaurados"), false, false)
            if (cb) cb(r)
        })
    }
    function undo(): void {
        const u = undoStack.pop()
        undoRev++
        if (!u) { note("Nada para desfazer", false, false); return }
        const fin = r => { if (!errs(r)) note("Desfeito", false, false) }
        if (u.kind === "trash") run("restore", { items: u.items }, "Desfazendo", fin)
        else if (u.kind === "rename") run("rename", { path: u.to, name: base(u.from) }, "Desfazendo", fin)
        else if (u.kind === "create") run("trash", { paths: u.paths }, "Desfazendo", fin)
        else if (u.kind === "copy") {
            run("trash", { paths: u.created }, "Desfazendo", r => { if (u.replaced.length) run("restore", { items: u.replaced }, "Desfazendo", fin); else fin(r) })
        } else if (u.kind === "move") {
            // devolve cada item a pasta de onde saiu; depois traz de volta o que foi substituido
            const groups = {}
            for (const p of u.moved) (groups[parent(p[0])] = groups[parent(p[0])] || []).push(p[1])
            const ks = Object.keys(groups)
            let left = ks.length
            for (const d of ks) run("move", { srcs: groups[d], dest: d }, "Desfazendo", r => {
                errs(r)
                if (--left === 0) { if (u.replaced.length) run("restore", { items: u.replaced }, "Desfazendo", fin); else note("Desfeito", false, false) }
            })
        }
    }

    // ---------- area de transferencia (interna + a do sistema em text/uri-list, para colar em outros apps) ----------
    property var clip: ({ paths: [], cut: false })
    function setClip(paths: var, cut: bool): void {
        clip = { paths: paths, cut: cut }
        Quickshell.execDetached(["wl-copy", "--type", "text/uri-list", paths.map(p => Places.toUri(p)).join("\r\n")])
        note((cut ? "Recortado: " : "Copiado: ") + (paths.length === 1 ? base(paths[0]) : plural(paths.length, "item", "itens")), false, false)
    }
    property string pasteDest: ""
    function paste(dest: string): void { pasteDest = dest; pasteProc.running = false; pasteProc.running = true }
    Process {
        id: pasteProc
        command: ["sh", "-c", "wl-paste -n -t text/uri-list 2>/dev/null || wl-paste -n -t x-special/gnome-copied-files 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                let cut = false
                const paths = []
                for (const l of text.split(/\r?\n/)) {
                    if (l === "cut") cut = true
                    else if (l.startsWith("file://")) paths.push(Places.fromUri(l))
                }
                // o que o proprio app copiou: vale o "recortar" interno
                if (paths.length && paths.join("\n") === root.clip.paths.join("\n")) cut = root.clip.cut
                if (!paths.length) { root.note("Nada para colar", false, false); return }
                root.transfer(paths, root.pasteDest, cut, r => { if (cut) root.clip = { paths: [], cut: false } })
            }
        }
    }

    // ---------- abrir ----------
    function open(path: string): void {
        req("openNative", { path: path }, r => {
            if (r.error) root.note(root.base(path) + " · " + r.error, false, true)
            else if (!r.launched) Quickshell.execDetached(["gio", "open", path])
        })
    }
    signal defaultResult(int requestId, string fileType, var result)
    function setDefault(path: string, fileType: string, app: string): int {
        const id = req("setDefault", { path: path, type: fileType, app: app }, r => root.defaultResult(id, fileType, r))
        return id
    }
    function openWith(path: string, desktopFile: string): void { Quickshell.execDetached(["gio", "launch", desktopFile, path]) }
    // o terminal padrao do shell (Terminal.term, exportado no theme-now.json), aberto ja na pasta (diretorio de trabalho)
    function terminal(dir: string): void { Quickshell.execDetached({ command: [Theme.v("terminal", "kitty")], workingDirectory: dir }) }

    // estilo dos icones: quem guarda e o shell (settings.json, exportado no theme-now.json); o app so pede pelo IPC
    function setIconStyle(v: string): void { Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "panels", "set", "filesIconStyle", JSON.stringify(v)]) }

    // ---------- miniaturas: pedidas 150 ms depois que a rolagem para, so dos itens visiveis (DMS, DESEMPENHO.md) ----------
    property var thumbUrl: ({})    // "caminho|tamanho|mtime" -> url ("" = sem miniatura)
    property var pending: ({})
    property var flying: ({})      // "caminho|tamanho" -> chave completa
    property int thumbRev: 0
    function thumb(path: string, size: int, mtime: real): var { return thumbUrl[path + "|" + size + "|" + mtime] }
    function want(path: string, size: int, mtime: real): void {
        const k = path + "|" + size + "|" + mtime
        if (thumbUrl[k] !== undefined || flying[path + "|" + size] === k) return
        pending[k] = { path: path, size: size, k: k }
        settle.restart()
    }
    function unwant(path: string, size: int, mtime: real): void {
        const k = path + "|" + size + "|" + mtime
        if (pending[k]) delete pending[k]
        else if (flying[path + "|" + size] === k) { delete flying[path + "|" + size]; send({ op: "unthumb", path: path }) }
    }
    Timer {
        id: settle
        interval: 150
        onTriggered: {
            for (const k in root.pending) {
                const p = root.pending[k]
                root.flying[p.path + "|" + p.size] = p.k
                root.send({ op: "thumb", path: p.path, size: p.size })
            }
            root.pending = ({})
        }
    }
    function thumbDone(m: var): void {
        const f = m.path + "|" + (m.size ?? 256), k = flying[f]
        if (!k) return
        delete flying[f]
        thumbUrl[k] = m.url || ""
        bump.start()
    }
    Timer { id: bump; interval: 50; onTriggered: root.thumbRev++ }
}
