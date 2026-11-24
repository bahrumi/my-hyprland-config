// Arte dos icones do app: formas proprias em SVG (pasta de duas camadas, folha com dobra) geradas com as cores do tema
// (data: URL, sem gravar arquivo; troca sozinha quando o tema muda) e o emblema de cada item: glifo de marca da linguagem
// (estilo Zed/VS Code), do tipo de arquivo ou da pasta especial.
// Glifos: a Nerd Font que o shell ja usa (JetBrainsMono Nerd Font Propo), local, nada baixado. Fontes e licencas em
// FONTES.md. Pastas usam o destaque; folhas, a superficie e o texto; marcas, a cor delas suavizada para o tema.
pragma Singleton

import Quickshell
import QtQuick
import "shapes.js" as Shapes

Singleton {
    id: root
    function hex(c: color): string { return Qt.rgba(c.r, c.g, c.b, 1).toString() }
    function mix(a: color, b: color, t: real): color { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }

    // ---------- cores ----------
    readonly property color front: Theme.light ? mix(Theme.accent, "#ffffff", 0.1) : Theme.accent
    readonly property color frontTop: mix(front, "#ffffff", Theme.light ? 0.22 : 0.16)
    readonly property color back: mix(Theme.accent, Theme.bg, Theme.light ? 0.3 : 0.42)
    readonly property color ink: Qt.rgba(Theme.accentText.r, Theme.accentText.g, Theme.accentText.b, 0.72)   // emblema sobre a pasta
    readonly property color sheetC: Theme.light ? mix(Theme.bg, Theme.text, 0.13) : mix(Theme.cardHi, Theme.text, 0.15)
    readonly property color foldC: Theme.light ? mix(Theme.bg, Theme.text, 0.26) : mix(Theme.cardHi, Theme.text, 0.32)
    // cor de marca suavizada: o matiz da marca com saturacao e luz do tema (nada berrante sobre o fundo do shell)
    function soft(h: string): color { const c = Qt.color(h); return Qt.hsla(c.hslHue < 0 ? 0 : c.hslHue, Math.min(c.hslSaturation, 0.6), Theme.light ? 0.4 : 0.72, 1) }

    // cores do realce de sintaxe (pre-visualizacao e painel)
    // matizes de editor (palavra-chave no matiz do destaque, texto verde, numero laranja) harmonizados com o tema, com
    // saturacao propria: o destaque do Material escuro e pastel e o codigo ficava quase branco
    function codeTone(h: real): color { return Qt.hsla(h / 360, 0.62, Theme.light ? 0.38 : 0.7, 1) }
    readonly property var hl: ({ kw: hex(codeTone(Math.max(0, Theme.accent.hslHue) * 360)), str: hex(codeTone(harmonize(110))), num: hex(codeTone(harmonize(30))), com: hex(Theme.muted) })
    function textual(name, path): bool { const k = Mime.kind(name, path); return k === "text" || k === "code" || k === "html" || k === "script" || (k === "" && Mime.suffix(name) === "") || langs[Mime.suffix(name)] !== undefined || files[name.toLowerCase()] !== undefined }

    // ---------- formas (grade de 48, cantos de 4 como o resto do shell) ----------
    readonly property string folderShape: 'M5 13a4 4 0 0 1 4-4h9.2a3 3 0 0 1 2.1.9l2.4 2.4a3 3 0 0 0 2.1.9H39a4 4 0 0 1 4 4v19a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z'
    readonly property string frontShape: 'M5 21a4 4 0 0 1 4-4h30a4 4 0 0 1 4 4v15a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z'
    // estilo dos icones (Configuracoes > Aplicativos > Arquivos, ou o menu do app): layers | flat | line | system.
    // Os tres proprios saem do shapes.js (o mesmo desenho do icone da dock); "system" usa o tema de icones instalado
    readonly property string style: ["layers", "flat", "line", "system"].indexOf(Theme.v("iconStyle", "layers")) >= 0 ? Theme.v("iconStyle", "layers") : "layers"
    readonly property bool own: style !== "system"
    readonly property color lineC: Theme.light ? mix(Theme.text, Theme.bg, 0.35) : mix(Theme.text, Theme.bg, 0.3)
    function url(s: string): string { return "data:image/svg+xml;utf8," + encodeURIComponent(s) }
    // px: tamanho em pixels de tela (vai dentro do SVG; o sourceSize nao vale para data: URL)
    function folderUrl(f: color, small: bool, px: int): string { return url(Shapes.folder(style, hex(f), Theme.light, small, px)) }
    readonly property string folder: folderUrl(front, false, 0)
    function sheetOf(small: bool, px: int): string { return url(Shapes.sheet(style, hex(sheetC), hex(foldC), hex(lineC), small, px)) }
    // ---------- cor de pasta (menu de contexto): guarda o nome ("green") ou o matiz ("h:210"), nunca o hex ----------
    // as cores prontas giram ate 15 graus na direcao do destaque (Blend.harmonize do Material) e pegam saturacao e claridade
    // do tema: continuam distinguiveis, mas combinam com ele e mudam junto
    readonly property var colorNames: ["red", "orange", "yellow", "green", "blue", "purple"]
    readonly property var colorHues: ({ red: 2, orange: 28, yellow: 48, green: 135, blue: 212, purple: 272 })
    readonly property var colorLabels: ({ red: "Vermelho", orange: "Laranja", yellow: "Amarelo", green: "Verde", blue: "Azul", purple: "Roxo" })
    function harmonize(h: real): real {
        const a = Math.max(0, Theme.accent.hslHue) * 360
        const dlt = ((a - h + 540) % 360) - 180
        return (h + Math.sign(dlt) * Math.min(Math.abs(dlt) * 0.5, 15) + 360) % 360
    }
    function hueOf(key: string): real {
        if (key.startsWith("h:")) return (parseFloat(key.substring(2)) % 360 + 360) % 360
        return colorHues[key] !== undefined ? harmonize(colorHues[key]) : -1
    }
    function tintOf(key: string): color {
        const h = hueOf(key)
        if (h < 0) return front
        const s = Math.max(0.45, Math.min(0.8, Theme.accent.hslSaturation)), l = Math.max(0.38, Math.min(0.8, Theme.accent.hslLightness))
        return Qt.hsla(h / 360, s, l, 1)
    }
    function folderOf(key: string, small: bool, px: int): string { return folderUrl(!key || hueOf(key) < 0 ? front : tintOf(key), small, px) }
    function inkOf(key: string): color {
        if (style === "line") return !key || hueOf(key) < 0 ? front : tintOf(key)   // contorno: emblema na cor do traco
        if (!key || hueOf(key) < 0) return ink
        const f = tintOf(key)
        return f.hslLightness > 0.6 ? Qt.hsla(f.hslHue, 0.45, 0.2, 0.72) : Qt.hsla(f.hslHue, 0.3, 0.94, 0.85)
    }

    // ---------- estilo "do sistema": o tema de icones instalado (pastas coloridas do Papirus quando existem) ----------
    readonly property var sysColors: ({ red: "folder-red", orange: "folder-orange", yellow: "folder-yellow", green: "folder-green", blue: "folder-blue", purple: "folder-violet" })
    readonly property var sysHues: [[0, "folder-red"], [18, "folder-deeporange"], [32, "folder-orange"], [52, "folder-yellow"], [120, "folder-green"],
        [170, "folder-teal"], [190, "folder-cyan"], [212, "folder-blue"], [240, "folder-indigo"], [272, "folder-violet"], [300, "folder-magenta"], [330, "folder-pink"], [360, "folder-red"]]
    readonly property var sysNames: ({ ".git": "folder-git", "node_modules": "folder-nodejs", "src": "folder-code", "docs": "folder-documents", "build": "folder-build" })
    function sysFolder(name: string, path: string, key: string): string {
        let c = sysColors[key] ?? ""
        if (!c && key.startsWith("h:")) { const h = hueOf(key); let best = 999; for (const e of sysHues) if (Math.abs(e[0] - h) < best) { best = Math.abs(e[0] - h); c = e[1] } }
        if (c) return Mime.first([c, "folder"])
        const n = sysNames[name.toLowerCase()]
        return n ? Mime.first([n, "folder"]) : Mime.folder(path)
    }
    readonly property var sysMime: ({
        py: "text-x-python", rs: "text-rust", c: "text-x-csrc", h: "text-x-chdr", cpp: "text-x-c++src", cc: "text-x-c++src", hpp: "text-x-c++hdr",
        go: "text-x-go", java: "text-x-java", lua: "text-x-lua", js: "application-javascript", mjs: "application-javascript", ts: "text-x-typescript",
        sh: "application-x-shellscript", bash: "application-x-shellscript", zsh: "application-x-shellscript", json: "application-json",
        md: "text-x-markdown", html: "text-html", htm: "text-html", css: "text-css", nix: "text-x-nix", toml: "application-toml",
        yaml: "application-x-yaml", yml: "application-x-yaml", qml: "text-x-qml", rb: "application-x-ruby", php: "application-x-php", sql: "text-x-sql"
    })
    function sysFile(name, path): string { const m = sysMime[Mime.suffix(name)]; return m ? Mime.first([m]) || Mime.icon(name, false, path ?? "") : Mime.icon(name, false, path ?? "") }


    // ---------- emblemas ----------
    // extensao -> [glifo, cor da marca]
    readonly property var langs: ({
        py: [0xF0320, "#3776AB"], pyw: [0xF0320, "#3776AB"], ipynb: [0xF0320, "#F37626"],
        rs: [0xF1617, "#DEA584"], c: [0xF0671, "#6A8CC7"], h: [0xF0671, "#6A8CC7"],
        cpp: [0xF0672, "#F34B7D"], cc: [0xF0672, "#F34B7D"], cxx: [0xF0672, "#F34B7D"], hpp: [0xF0672, "#F34B7D"], hh: [0xF0672, "#F34B7D"], hxx: [0xF0672, "#F34B7D"],
        cs: [0xF031B, "#9B4F96"], js: [0xF031E, "#F1E05A"], mjs: [0xF031E, "#F1E05A"], cjs: [0xF031E, "#F1E05A"],
        ts: [0xF06E6, "#3178C6"], mts: [0xF06E6, "#3178C6"], cts: [0xF06E6, "#3178C6"], jsx: [0xF0708, "#61DAFB"], tsx: [0xF0708, "#61DAFB"],
        go: [0xF07D3, "#00ADD8"], java: [0xF0B37, "#B07219"], kt: [0xF1219, "#A97BFF"], kts: [0xF1219, "#A97BFF"],
        lua: [0xF08B1, "#5D7FD6"], html: [0xF031D, "#E34C26"], htm: [0xF031D, "#E34C26"], xhtml: [0xF031D, "#E34C26"],
        css: [0xF031C, "#1572B6"], scss: [0xF031C, "#C6538C"], sass: [0xF031C, "#C6538C"], less: [0xF031C, "#1D365D"],
        md: [0xF0354, "#519ABA"], markdown: [0xF0354, "#519ABA"], php: [0xF031F, "#777BB4"], rb: [0xF0D2D, "#CC342D"],
        hs: [0xF0C92, "#5E5086"], r: [0xF07D4, "#198CE7"], json: [0xF0626, "#CBCB41"], jsonc: [0xF0626, "#CBCB41"],
        xml: [0xF05C0, "#E37933"], sh: [0xF1183, "#89E051"], bash: [0xF1183, "#89E051"], zsh: [0xF1183, "#89E051"], fish: [0xF1183, "#89E051"],
        nix: [0xF313, "#7EBAE4"], toml: [0xE6B2, "#9C4221"], yaml: [0xF0169, "#CB171E"], yml: [0xF0169, "#CB171E"],
        qml: [0xF0174, "#41CD52"], zig: [0xE6A9, "#EC915C"], vim: [0xE62B, "#019733"], sql: [0xF01BC, "#E38C00"],
        db: [0xF01BC, "#E38C00"], sqlite: [0xF01BC, "#E38C00"], swift: [0xF06E5, "#F05138"], vue: [0xF0844, "#41B883"],
        glsl: [0xF0174, "#5586A4"], frag: [0xF0174, "#5586A4"], vert: [0xF0174, "#5586A4"], lock: [0xF033E, ""]
    })
    // nome inteiro (minusculo) -> [glifo, cor]
    readonly property var files: ({
        "dockerfile": [0xF0868, "#2496ED"], "containerfile": [0xF0868, "#2496ED"], "docker-compose.yml": [0xF0868, "#2496ED"], "compose.yaml": [0xF0868, "#2496ED"],
        "makefile": [0xF1322, "#6D8086"], "cmakelists.txt": [0xF1322, "#6D8086"], "meson.build": [0xF1322, "#6D8086"],
        "package.json": [0xF06F7, "#CB3837"], "package-lock.json": [0xF06F7, "#CB3837"], "cargo.toml": [0xF1617, "#DEA584"], "cargo.lock": [0xF1617, "#DEA584"],
        "flake.nix": [0xF313, "#7EBAE4"], ".gitignore": [0xF02A2, "#F14E32"], ".gitattributes": [0xF02A2, "#F14E32"], ".gitmodules": [0xF02A2, "#F14E32"],
        "license": [0xF0FC3, ""], "license.md": [0xF0FC3, ""], "copying": [0xF0FC3, ""], ".env": [0xF0306, ""], "readme.md": [0xF00BA, "#519ABA"],
        ".vimrc": [0xE62B, "#019733"], "pkgbuild": [0xF03D7, "#1793D1"]
    })
    // tipo geral (Mime.kind) -> [glifo, papel do tema ou cor]
    readonly property var kinds: ({
        image: [0xF02E9, "tertiary"], svg: [0xF02E9, "tertiary"], video: [0xF0567, "secondary"], audio: [0xF075A, "accent"],
        archive: [0xF003C, "#C8A26B"], pdf: [0xF0226, "#E5252A"], doc: [0xF022C, "#2B579A"], sheet: [0xF021B, "#217346"],
        slides: [0xF0227, "#D24726"], font: [0xF06D6, ""], exec: [0xF035B, "accent"], script: [0xF1183, "#89E051"], disc: [0xF02CA, ""], text: [0xF09A8, ""],
        code: [0xF0174, ""], html: [0xF031D, "#E34C26"]
    })
    function tone(c: string): color {
        if (c === "") return Theme.muted
        if (c === "accent") return Theme.accent
        if (c === "secondary") return Theme.v("secondary", Theme.accent)
        if (c === "tertiary") return Theme.v("tertiary", Theme.accent)
        return soft(c)
    }
    // {g: glifo (0 = nenhum), c: cor, label: extensao para tipo desconhecido}
    function fileEmblem(name, path): var {
        const low = name.toLowerCase()
        const f = files[low]
        if (f) return { g: f[0], c: tone(f[1]), label: "" }
        const i = low.lastIndexOf("."), ext = i > 0 ? low.substring(i + 1) : ""
        const l = langs[ext]
        if (l) return { g: l[0], c: tone(l[1]), label: "" }
        const k = kinds[Mime.kind(name, path)]
        if (k) return { g: k[0], c: tone(k[1]), label: "" }
        return { g: ext === "" ? 0xF09A8 : 0, c: Theme.muted, label: ext.length <= 4 ? ext.toUpperCase() : "" }
    }
    readonly property var folderNames: ({
        ".git": 0xF02A2, "node_modules": 0xF06F7, "src": 0xF0174, "source": 0xF0174, "lib": 0xF0174, ".github": 0xF02A4,
        ".config": 0xF0493, "config": 0xF0493, "build": 0xF03D7, "dist": 0xF03D7, "target": 0xF03D7, "out": 0xF03D7,
        "docs": 0xF00BA, "doc": 0xF00BA, "test": 0xF0093, "tests": 0xF0093, "spec": 0xF0093, "assets": 0xF02E9,
        "images": 0xF02E9, "img": 0xF02E9, "icons": 0xF02E9, "scripts": 0xF018D, "bin": 0xF018D, ".venv": 0xF0320, "venv": 0xF0320,
        ".vscode": 0xF0174, "public": 0xF059F
    })
    function folderEmblem(name: string, path: string): int {
        if (path === "trash:") return 0xF01B4
        const d = Places.dirs
        if (path === Places.home) return 0xF02DC
        const byPath = {}
        byPath[d.DESKTOP] = 0xF0AAB; byPath[d.DOWNLOAD] = 0xF01DA; byPath[d.DOCUMENTS] = 0xF039E; byPath[d.PICTURES] = 0xF02F9
        byPath[d.MUSIC] = 0xF075A; byPath[d.VIDEOS] = 0xF0567; byPath[d.TEMPLATES] = 0xF09ED; byPath[d.PUBLICSHARE] = 0xF059F
        byPath[d.PROJECTS] = 0xF0169
        if (byPath[path]) return byPath[path]
        for (const v of Helper.devices) if (v.mounted && v.path === path) return v.removable ? 0xF0553 : 0xF02CA
        return folderNames[name.toLowerCase()] ?? 0
    }
}
