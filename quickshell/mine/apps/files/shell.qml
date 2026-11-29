//@ pragma AppId mine-files
// Arquivos: gerenciador de arquivos do shell "mine", em processo proprio (abrir, fechar ou atualizar nao mexe no shell).
//   abrir: apps/files/arquivos [pasta]   (ou: qs -p ~/.config/quickshell/mine/apps/files/shell.qml)
//   IPC:   qs -p .../apps/files/shell.qml ipc call files open <caminho com %XX>   (|quit)
// O caminho vai codificado (%20...): o ipc do qs nao aceita espaco, virgula nem colchete nos argumentos.
// O processo sai quando a ultima janela fecha.
import Quickshell
import Quickshell.Io
import QtQuick

ShellRoot {
    id: root
    settings.watchFiles: Quickshell.env("MINE_FILES_DEV") === "1"

    ListModel { id: wins }
    property int nextWin: 1
    function openWin(path: string): void { wins.append({ wid: nextWin++, start: path }) }
    function closeWin(wid: int): void {
        for (let i = 0; i < wins.count; i++) if (wins.get(i).wid === wid) { wins.remove(i); break }
        if (wins.count === 0) Qt.quit()
    }

    Instantiator {
        id: inst
        model: wins
        delegate: FilesWindow {
            onGone: root.closeWin(wid)
            onSpawn: p => root.openWin(p)
        }
    }

    IpcHandler {
        target: "files"
        function open(p: string): void { root.openWin(decodeURIComponent(p)) }
        function quit(): void { Qt.quit() }
        function windows(): int { return wins.count }
    }

    // sondas de teste (chamam as funcoes da janela mais nova; nunca tecla simulada). Argumentos com %XX.
    function w(): var { return inst.count ? inst.objectAt(inst.count - 1) : null }
    IpcHandler {
        target: "filesdev"
        function go(p: string): void { const q = decodeURIComponent(p); root.w().go(q.startsWith("/") || q === "trash:" ? q : root.w().path + "/" + q, false) }
        function sel(names: string): void { const ns = decodeURIComponent(names).split("|"); const b = root.w().parts.br; b.selectPaths(ns.map(n => n.startsWith("/") ? n : root.w().path + "/" + n)) }
        function view(v: string): void { root.w().setView(v) }
        function zoom(z: int): void { Prefs.zoom = z }
        function props(on: bool): void { root.w().inspectorOpen = on }
        function perms(bits: int): void { root.w().parts.props?.setBits(bits) }   // muda as permissoes do item selecionado
        function menu(): void { const b = root.w().parts.br; root.w().itemMenu(b.selRows, 300, 120) }
        function bgmenu(): void { root.w().bgMenu(500, 300) }
        function mainmenu(): void { root.w().mainMenu() }
        function closemenu(): void { root.w().parts.menu.close() }
        function preview(): void { const b = root.w().parts.br; if (b.selRows.length) root.w().parts.preview.show(b.selRows[0]) }
        function unpreview(): void { root.w().parts.preview.close() }
        function search(q: string): void { root.w().parts.search.text = decodeURIComponent(q) }
        function deep(): void { root.w().parts.br.deep = true }
        function rename(): void { const b = root.w().parts.br; root.w().renameAt(b.view.currentIndex) }
        function renameto(n: string): void { root.w().parts.nameField.text = decodeURIComponent(n); root.w().doRename() }
        function newfolder(): void { root.w().newFolder(false) }
        function copy(): void { Helper.setClip(root.w().sel.map(r => r.path), false) }
        function cut(): void { Helper.setClip(root.w().sel.map(r => r.path), true) }
        function paste(): void { Helper.paste(root.w().path) }
        function trash(): void { root.w().trashSel() }
        function undo(): void { Helper.undo() }
        function huepick(): void { const x = root.w(); x.parts.huePick.show(x.sel.filter(r => r.dir), "") }
        function color(v: string): void { const x = root.w(); x.setColor(x.sel, decodeURIComponent(v)) }
        function termtest(out: string): void { Quickshell.execDetached({ command: ["sh", "-c", "pwd > " + decodeURIComponent(out)], workingDirectory: root.w().path }) }
        function clip(ps: string): void { Helper.setClip(decodeURIComponent(ps).split("|"), false) }
        function answer(a: string): void { root.w().parts.conflict.answer(a) }
        function chooser(): void { root.w().parts.chooser.show(root.w().sel[0]) }
        function closeall(): void { root.w().parts.chooser.close(); root.w().parts.renamer.close(); root.w().parts.ask.close(); root.w().parts.menu.close() }
        function tab(p: string): void { const q = decodeURIComponent(p); root.w().newTab(q === "" ? root.w().path : q, q === "") }
        function tabgo(i: int): void { root.w().switchTo(i) }
        function tabclose(i: int): void { root.w().closeTab(i) }
        function tabreopen(): void { root.w().reopenTab() }
        function tabcycle(d: int): void { root.w().cycle(d) }
        function scroll(y: real): void { root.w().parts.br.view.contentY = y }
        function winmin(): void { root.w().minimized = true }
        function winmax(): void { root.w().toggleMax() }
        function frame(): string { const w = root.w().contentItem.Window.window; return JSON.stringify({ own: root.w().ownBar, frameless: !!(w && (w.flags & Qt.FramelessWindowHint)) }) }
        function tabs(): string { const x = root.w(); return JSON.stringify({ cur: x.cur, tabs: x.tabs.map((t, i) => i === x.cur ? x.path : t.path), y: Math.round(x.parts.br.view.contentY), sel: x.sel.map(r => r.name), q: x.parts.search.text, hist: x.hist.length, closed: x.closed.length }) }
        function state(): string { const x = root.w(); return JSON.stringify({ path: x.path, count: x.parts.br.count, sel: x.sel.map(r => r.name), mode: x.parts.br.mode, jobs: Helper.jobs.count, undo: Helper.undoLabel, free: x.free }) }
    }

    Component.onCompleted: openWin(Quickshell.env("MINE_FILES_OPEN") || "")
}
