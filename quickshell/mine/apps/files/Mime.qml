// Icone e tipo de cada arquivo pela extensao (rapido, sem tocar no disco). O icone vem do tema de icones pelo indice que o
// shell ja monta (scripts/icons.py -> ~/.cache/quickshell-mine/icons.json), sem o carregador do Qt/KDE.
// O tipo exato (content type) so e pedido ao ajudante quando precisa: "abrir com" e propriedades.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property var dirs: []
    property var ic: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell-mine/icons.json"
        printErrors: false
        onLoaded: { try { const j = JSON.parse(text()); root.dirs = j.dirs; root.ic = j.icons } catch (e) {} }
    }
    function res(n: string): string { const e = ic[n]; return e ? "file://" + dirs[e[0]] + "/" + n + e[1] : "" }
    function first(ns: var): string { for (const n of ns) { const u = res(n); if (u) return u } return "" }

    readonly property var groups: ({
        image: "png jpg jpeg webp gif bmp tif tiff avif heic heif ico jxl",
        svg: "svg svgz",
        video: "mp4 mkv webm mov avi m4v wmv flv mpg mpeg ts 3gp",
        audio: "mp3 flac ogg opus wav m4a aac wma aiff",
        pdf: "pdf",
        archive: "zip tar gz tgz xz txz bz2 tbz 7z rar zst lz4 deb rpm",
        doc: "doc docx odt rtf epub",
        sheet: "xls xlsx ods csv tsv",
        slides: "ppt pptx odp key",
        html: "html htm xhtml",
        code: "sh bash zsh fish py js mjs ts tsx jsx c h cpp hpp cc rs go java kt qml lua rb pl php cs swift frag vert glsl",
        text: "txt md markdown log conf cfg ini json jsonc yaml yml toml xml desktop service rules list srt",
        font: "ttf otf woff woff2",
        exec: "appimage exe run",
        disc: "iso img"
    })
    readonly property var bySuffix: {
        const m = {}
        for (const k in groups) for (const s of groups[k].split(" ")) m[s] = k
        return m
    }
    function suffix(name: string): string { const i = name.lastIndexOf("."); return i > 0 ? name.substring(i + 1).toLowerCase() : "" }
    // Um indice por pasta aberta, compartilhado entre janelas. A ultima vista libera o mapa e a consulta.
    property var execFolders: ({})
    Connections {
        target: Helper
        function onPermissionsResult(path, result) {
            if (!result.error) root.execFolders[Helper.parent(path)]?.restart()
        }
    }
    property Component execComponent: Component {
        Timer {
            id: scan
            required property string dir
            property var views: []
            property int requestId: 0
            property var types: ({})
            interval: 160
            onTriggered: {
                if (requestId) Helper.cancelReq(requestId)
                requestId = Helper.req("execs", { dir: dir }, r => {
                    scan.requestId = 0
                    if (r.error) return
                    const types = {}
                    for (const p of r.bins || []) types[p] = "exec"
                    for (const p of r.scripts || []) types[p] = "script"
                    scan.types = types
                })
            }
        }
    }
    function openFolder(dir, view) {
        let scan = execFolders[dir]
        if (!scan) {
            scan = execComponent.createObject(root, { dir: dir })
            const folders = Object.assign({}, execFolders)
            folders[dir] = scan
            execFolders = folders
        }
        scan.views.push(view)
        return scan
    }
    function closeFolder(scan, view) {
        const i = scan.views.indexOf(view)
        if (i < 0) return
        scan.views.splice(i, 1)
        if (scan.views.length) {
            if (i === 0) scan.views[0].observeExecs()
            return
        }
        scan.stop()
        if (scan.requestId) Helper.cancelReq(scan.requestId)
        const folders = Object.assign({}, execFolders)
        delete folders[scan.dir]
        execFolders = folders
        scan.destroy()
    }
    function kind(name, path): string {
        const known = bySuffix[suffix(name)]
        if (known || !path) return known ?? ""
        const dir = path.substring(0, path.lastIndexOf("/")) || "/"
        return execFolders[dir]?.types[path] ?? ""
    }
    readonly property var icons: ({
        image: ["image-x-generic"], svg: ["image-svg+xml", "image-x-generic"], video: ["video-x-generic"], audio: ["audio-x-generic"],
        pdf: ["application-pdf", "x-office-document"], archive: ["package-x-generic"], doc: ["x-office-document"],
        sheet: ["x-office-spreadsheet"], slides: ["x-office-presentation"], html: ["text-html", "text-x-generic"],
        code: ["text-x-script", "text-x-generic"], text: ["text-x-generic"], font: ["font-x-generic"],
        exec: ["application-x-executable"], script: ["text-x-script", "application-x-executable"], disc: ["media-optical", "drive-optical", "package-x-generic"]
    })
    function folder(p: string): string {
        const d = Places.dirs, h = Places.home
        const map = {}
        map[h] = "user-home"; map[d.DESKTOP] = "user-desktop"; map[d.DOCUMENTS] = "folder-documents"; map[d.DOWNLOAD] = "folder-download"
        map[d.PICTURES] = "folder-pictures"; map[d.MUSIC] = "folder-music"; map[d.VIDEOS] = "folder-videos"
        map[d.TEMPLATES] = "folder-templates"; map[d.PUBLICSHARE] = "folder-publicshare"; map[d.PROJECTS] = "folder-projects"
        return first([map[p] ?? "folder", "folder"])
    }
    function icon(name: string, isDir: bool, path: string): string {
        if (isDir) return folder(path)
        return first((icons[kind(name, path)] ?? []).concat(["text-x-generic", "application-x-generic"]))
    }
    readonly property var labels: ({
        image: "Imagem", svg: "Imagem SVG", video: "Vídeo", audio: "Áudio", pdf: "PDF", archive: "Arquivo compactado",
        doc: "Documento", sheet: "Planilha", slides: "Apresentação", html: "Página web", code: "Código", text: "Texto",
        font: "Fonte", exec: "Executável", script: "Script", disc: "Imagem de disco"
    })
    function label(name, isDir, path): string {
        if (isDir) return "Pasta"
        const l = labels[kind(name, path)]
        if (l) return l
        const s = suffix(name)
        return s ? "Arquivo " + s.toUpperCase() : "Arquivo"
    }
    // miniatura vale a pena: imagem (o PIL), video (um quadro), pdf (primeira pagina); svg o QML desenha direto
    function thumbable(name: string): bool { const k = kind(name); return k === "image" || k === "video" || k === "pdf" }
}
