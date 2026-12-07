// Tema do app: le o tema resolvido que o shell exporta (AppThemes.appTheme -> ~/.cache/quickshell-mine/theme-now.json).
// So leitura: o processo do app nao instancia o Settings do shell (seriam dois escritores do settings.json).
// Sem o arquivo (shell ainda sem o exportador), usa as cores padrao do shell e o vidro/destaque do settings.json.
// Material hibrido: vidro so na moldura (lateral e barra), conteudo quase solido (Liquid Glass da Apple, Mica do Windows).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property var t: ({})
    property var s: ({})
    FileView {
        path: Quickshell.env("MINE_FILES_THEME") || (Quickshell.env("HOME") + "/.cache/quickshell-mine/theme-now.json")   // MINE_FILES_THEME: outro tema, para testar
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.swap(JSON.parse(text())) } catch (e) {} }
    }
    // tema novo: as janelas congelam a foto, as cores (e as pastas, que sao SVG tingidos) trocam de uma vez por baixo e a
    // foto se funde nelas na GPU (ThemeFade/FadeLayer, as mesmas do shell). A primeira leitura entra direto
    function swap(nt) {
        if (JSON.stringify(nt) === JSON.stringify(root.t)) return
        if (Object.keys(root.t).length === 0) { root.t = nt; return }
        ThemeFade.run(() => root.t = nt)
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/mine/settings.json"
        printErrors: false
        onLoaded: { try { const j = JSON.parse(text()); root.s = { glass: j.glass, material: j.material, glassOpacity: j.glassOpacity, accent: j.accent } } catch (e) {} }
    }
    function v(k: string, d: var): var { return t[k] !== undefined ? t[k] : (s[k] !== undefined ? s[k] : d) }

    readonly property color bg: v("bg", "#17161d")
    readonly property color sidebar: v("sidebar", "#1d1c25")
    readonly property color card: v("card", "#23222c")
    readonly property color cardHi: v("cardHi", "#2d2c39")
    readonly property color border: v("border", "#33313f")
    readonly property color text: v("text", "#e8e3ee")
    readonly property color muted: v("muted", "#8f8a99")
    readonly property color accent: v("accent", "#bb9af7")
    readonly property color accentText: v("accentText", "#15131a")
    readonly property color danger: v("danger", "#f7768e")
    readonly property color container: v("primaryContainer", Qt.tint(bg, Qt.rgba(accent.r, accent.g, accent.b, 0.34)))
    readonly property color containerInk: v("primaryContainerInk", text)
    readonly property color tertiary: v("tertiary", accent)
    // barra de botoes do shell (a Minebar): o Arquivos desenha a propria com as abas quando ela vale (on); estilo, lado, altura
    readonly property var bars: v("bars", null)
    readonly property bool light: v("mode", "dark") === "light"
    readonly property string sysFont: Qt.fontFamilies().indexOf("Adwaita Sans") >= 0 ? "Adwaita Sans" : Qt.application.font.family
    readonly property string font: v("font", sysFont)
    readonly property string mono: v("mono", "monospace")
    readonly property real speed: Math.max(0.25, v("animSpeed", 1))
    function dur(ms: int): int { return Math.round(ms / speed) }

    // vidro: a mesma opacidade da moldura do shell; conteudo a 94% (contraste fixo da lista, so tingido pelo fundo)
    readonly property bool glass: v("glass", false)
    // material das superficies: "solid" | "glass" (Glassmorphism, o visual atual) | "liquid" (Liquid Glass); sem o campo, deduzido de `glass`
    readonly property string material: { const m = v("material", ""); return m === "solid" || m === "glass" || m === "liquid" ? m : (glass ? "glass" : "solid") }
    readonly property bool liquid: material === "liquid"
    readonly property real frameA: glass ? Math.max(0.5, Math.min(1, v("glassOpacity", 60) / 100)) : 1
    readonly property real contentA: glass ? 0.94 : 1
    function glassy(c: color): color { return Qt.rgba(c.r, c.g, c.b, frameA) }
    function solid(c: color): color { return Qt.rgba(c.r, c.g, c.b, contentA) }

    readonly property color fill: Qt.rgba(text.r, text.g, text.b, 0.07)
    readonly property color fillHi: Qt.rgba(text.r, text.g, text.b, 0.12)
    readonly property color track: Qt.rgba(bg.r, bg.g, bg.b, 0.55)
    readonly property color line: Qt.rgba(text.r, text.g, text.b, 0.08)
    function tint(a: real): color { return Qt.rgba(accent.r, accent.g, accent.b, a) }
    readonly property int radius: Math.round(10 * v("roundness", 100) / 100)

    // ---- previa "vidro fosco": superficies claras e translucidas sobre o desfoque do Hyprland, borda de luz em volta toda ----
    function wash(c: color, k: real, a: real): color { return Qt.rgba(c.r + (1 - c.r) * k, c.g + (1 - c.g) * k, c.b + (1 - c.b) * k, a) }
    // claro mais opaco que o escuro: com o mesmo tanto de fundo passando, o branco virava um cinza sujo nos wallpapers de meio-tom
    readonly property color winTop: wash(Qt.tint(bg, Qt.rgba(accent.r, accent.g, accent.b, 0.14)), light ? 0.42 : 0.05, light ? 0.72 : 0.58)
    readonly property color winBot: wash(bg, light ? 0.32 : 0.0, light ? 0.80 : 0.66)
    readonly property color paneTop: Qt.rgba(1, 1, 1, light ? 0.28 : 0.075)
    readonly property color paneBot: Qt.rgba(1, 1, 1, light ? 0.18 : 0.035)
    readonly property color pillTop: Qt.rgba(1, 1, 1, light ? 0.55 : 0.20)
    readonly property color pillBot: Qt.rgba(1, 1, 1, light ? 0.42 : 0.12)
    readonly property color rimHi: Qt.rgba(1, 1, 1, light ? 0.7 : 0.40)
    readonly property color rimLo: Qt.rgba(1, 1, 1, light ? 0.24 : 0.09)
    readonly property color hover: Qt.rgba(1, 1, 1, light ? 0.25 : 0.06)
    readonly property int frostR: Math.round(16 * v("roundness", 100) / 100)
}
