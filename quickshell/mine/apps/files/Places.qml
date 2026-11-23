// Lugares da barra lateral: pastas do usuario (user-dirs.dirs), favoritos (~/.config/gtk-3.0/bookmarks, os mesmos do
// Thunar e dos dialogos GTK) e a lixeira. Os favoritos que ja sao pastas do usuario nao repetem na secao Favoritos.
// Teste sem tocar nos favoritos reais: MINE_FILES_BOOKMARKS=/outro/arquivo.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string trashDir: home + "/.local/share/Trash/files"
    property var dirs: ({})
    property var lines: []      // linhas do arquivo de favoritos (as que nao sao file:// ficam intactas ao gravar)

    FileView {
        path: root.home + "/.config/user-dirs.dirs"
        printErrors: false
        onLoaded: {
            const d = {}
            for (const l of text().split("\n")) {
                const m = l.match(/^XDG_(\w+)_DIR="(.*)"/)
                if (m) d[m[1]] = m[2].replace("$HOME", root.home)
            }
            root.dirs = d
        }
    }
    function dir(k: string, fb: string): string { return dirs[k] || (home + "/" + fb) }
    function base(p: string): string { const s = p.replace(/\/+$/, ""); return s.substring(s.lastIndexOf("/") + 1) || "/" }

    readonly property var places: [
        { name: "Pasta pessoal", path: home, icon: "home" },
        { name: base(dir("DESKTOP", "Desktop")), path: dir("DESKTOP", "Desktop"), icon: "desktop" },
        { name: base(dir("DOCUMENTS", "Documents")), path: dir("DOCUMENTS", "Documents"), icon: "docs" },
        { name: base(dir("DOWNLOAD", "Downloads")), path: dir("DOWNLOAD", "Downloads"), icon: "download" },
        { name: base(dir("PICTURES", "Pictures")), path: dir("PICTURES", "Pictures"), icon: "images" },
        { name: base(dir("MUSIC", "Music")), path: dir("MUSIC", "Music"), icon: "music" },
        { name: base(dir("VIDEOS", "Videos")), path: dir("VIDEOS", "Videos"), icon: "video" }
    ]
    readonly property var fixed: places.map(p => p.path)

    FileView {
        id: bm
        path: Quickshell.env("MINE_FILES_BOOKMARKS") || (root.home + "/.config/gtk-3.0/bookmarks")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.lines = text().split("\n").filter(l => l.trim() !== "")
        onLoadFailed: root.lines = []
    }
    function toUri(p: string): string { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    function fromUri(u: string): string { try { return decodeURIComponent(u.substring(7)) } catch (e) { return "" } }
    readonly property var bookmarks: lines.map(l => {
        const i = l.indexOf(" "), uri = i > 0 ? l.substring(0, i) : l, label = i > 0 ? l.substring(i + 1) : ""
        const p = uri.startsWith("file://") ? fromUri(uri) : ""
        return { uri: uri, path: p, name: label || (p ? base(p) : uri) }
    }).filter(b => b.path !== "")
    readonly property var favorites: bookmarks.filter(b => fixed.indexOf(b.path) < 0)
    function isFav(p: string): bool { return bookmarks.some(b => b.path === p) }
    function addFav(p: string): void { if (!isFav(p)) save(lines.concat([toUri(p)])) }
    function removeFav(p: string): void { save(lines.filter(l => { const u = l.split(" ")[0]; return !(u.startsWith("file://") && fromUri(u) === p) })) }
    function save(ls: var): void { lines = ls; bm.setText(ls.join("\n") + "\n") }

    // nome amigavel de um caminho (pasta pessoal, pastas do usuario, raiz)
    function title(p: string): string {
        if (p === "trash:") return "Lixeira"
        if (p === home) return "Pasta pessoal"
        if (p === "/") return "Sistema de arquivos"
        return base(p)
    }
}
