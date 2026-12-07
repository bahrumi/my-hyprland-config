// Cores e medidas da janela de configuracoes e dos paineis (a cor de destaque vem de Settings.accent).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    // fundo OLED so vale no escuro (texto escuro sobre preto puro nao se le); no claro, a paleta do tema
    readonly property bool oled: Settings.uiOled && !lightMode
    readonly property color bg: oled ? "#000000" : Settings.themeOn ? ThemeColors.background : "#17161d"
    readonly property color sidebar: oled ? "#000000" : Settings.themeOn ? ThemeColors.surface : "#1d1c25"
    readonly property color card: oled ? "#0c0c0e" : Settings.themeOn ? ThemeColors.surfaceHigh : "#23222c"
    // pilula do item ativo / hover: no escuro um passo mais clara que o cartao; no claro um passo mais escura (mais clara viraria branco, igual a lateral); no OLED um cinza proprio
    readonly property color cardHi: oled ? "#1c1c20" : Settings.themeOn ? (lightMode ? Qt.darker(ThemeColors.surfaceHigh, 1.06) : Qt.lighter(ThemeColors.surfaceHigh, 1.18)) : "#2d2c39"
    readonly property color border: Settings.themeOn ? ThemeColors.outline : "#33313f"
    readonly property color text: Settings.themeOn ? ThemeColors.text : "#e8e3ee"
    readonly property color muted: Settings.themeOn ? ThemeColors.muted : "#8f8a99"
    readonly property color accent: Settings.accent
    // fontes (Aparencia > Fontes): vazio = a do sistema
    // fonte padrao: Adwaita Sans (a da interface do GNOME, derivada da Inter: desenho limpo, numeros tabulares, varios pesos);
    // sem ela instalada, a do sistema
    readonly property string sysFont: Qt.fontFamilies().indexOf("Adwaita Sans") >= 0 ? "Adwaita Sans" : Qt.application.font.family
    readonly property string font: Settings.fontUi !== "" ? Settings.fontUi : sysFont
    // papeis de fonte (Aparencia > Fontes): vazio = a da interface
    readonly property string fontNumbers: Settings.fontNumbers !== "" ? Settings.fontNumbers : font      // relogios e numeros grandes
    readonly property string fontTitle: Settings.fontTitle !== "" ? Settings.fontTitle : font          // titulos dos cartoes
    readonly property string fontReading: Settings.fontReading !== "" ? Settings.fontReading : font    // texto longo (notas)
    readonly property string fontExpressive: Settings.fontExpressive !== "" ? Settings.fontExpressive : font   // textos decorativos dos widgets
    readonly property string mono: Settings.fontMono !== "" ? Settings.fontMono : "monospace"
    readonly property color accentText: Settings.themeOn ? ThemeColors.primaryInk : "#15131a"
    readonly property color danger: Settings.themeOn ? ThemeColors.error : "#f7768e"
    // ---- tons da paleta (Material): o shell inteiro pode usar mais que o destaque ----
    // com o tema desligado eles saem da cor de destaque escolhida (secundaria e terciaria giram o matiz)
    readonly property bool themed: Settings.themeOn
    function hue(c: color, dh: real, l: real): color { return Qt.hsla((c.hslHue + dh + 1) % 1, Math.max(0.35, c.hslSaturation * 0.85), l, 1) }
    readonly property color primary: accent
    readonly property color secondary: themed ? ThemeColors.secondary : hue(accent, 0.1, 0.72)
    readonly property color tertiary: themed ? ThemeColors.tertiary : hue(accent, -0.12, 0.74)
    readonly property color primaryContainer: themed ? ThemeColors.primaryContainer : Qt.tint(bg, Qt.rgba(accent.r, accent.g, accent.b, 0.34))
    readonly property color secondaryContainer: themed ? ThemeColors.secondaryContainer : Qt.tint(bg, Qt.rgba(secondary.r, secondary.g, secondary.b, 0.3))
    readonly property color tertiaryContainer: themed ? ThemeColors.tertiaryContainer : Qt.tint(bg, Qt.rgba(tertiary.r, tertiary.g, tertiary.b, 0.3))
    readonly property color primaryContainerInk: themed ? ThemeColors.primaryContainerInk : Qt.tint(text, Qt.rgba(accent.r, accent.g, accent.b, 0.3))
    readonly property color secondaryContainerInk: themed ? ThemeColors.secondaryContainerInk : Qt.tint(text, Qt.rgba(secondary.r, secondary.g, secondary.b, 0.3))
    readonly property color tertiaryContainerInk: themed ? ThemeColors.tertiaryContainerInk : Qt.tint(text, Qt.rgba(tertiary.r, tertiary.g, tertiary.b, 0.3))
    readonly property color secondaryInk: themed ? ThemeColors.secondaryInk : "#15131a"
    readonly property color tertiaryInk: themed ? ThemeColors.tertiaryInk : "#15131a"
    readonly property color surfaceLow: themed ? ThemeColors.surfaceLow : "#1a1920"
    readonly property color surfaceHighest: themed ? ThemeColors.surfaceHighest : "#32313d"

    // a mesma cor clareada (tema escuro) ou escurecida (claro) ate dar para ler texto nela sobre o fundo
    function readable(c: color): color {
        const l = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
        if (!lightMode) return l < 0.55 ? Qt.lighter(c, 1 + (0.62 - l) * 2.4) : c
        return l > 0.5 ? Qt.darker(c, 1 + (l - 0.42) * 2.4) : c
    }
    function role(id: string): color {
        switch (id) {
        case "primary": return primary
        case "secondary": return secondary
        case "tertiary": return tertiary
        case "primaryContainer": return primaryContainer
        case "secondaryContainer": return secondaryContainer
        case "tertiaryContainer": return tertiaryContainer
        case "onPrimaryContainer": return primaryContainerInk
        case "onSecondaryContainer": return secondaryContainerInk
        case "onTertiaryContainer": return tertiaryContainerInk
        case "surfaceHigh": return card
        case "surfaceLow": return surfaceLow
        case "surfaceHighest": return surfaceHighest
        case "bg": return bg
        case "onPrimary": return accentText
        case "onSecondary": return secondaryInk
        case "onTertiary": return tertiaryInk
        case "surfaceVariant": return themed ? ThemeColors.surfaceHighest : surfaceHighest
        case "error": return danger
        case "onError": return "#2b0b10"
        case "scrim": return "#000000"
        case "track": return track
        case "muted": return muted
        case "outline": return border
        default: return text
        }
    }
    // os tons de uma familia (o widget com tom "secundaria" usa a secundaria, o container dela e o texto sobre ele;
    // "par" e a cor companheira para um segundo elemento, como o ponteiro dos minutos)
    function family(id: string): var {
        if (id === "secondary") return { main: secondary, cont: secondaryContainer, contInk: secondaryContainerInk, mainInk: secondaryInk, pair: tertiary, third: primary }
        if (id === "tertiary") return { main: tertiary, cont: tertiaryContainer, contInk: tertiaryContainerInk, mainInk: tertiaryInk, pair: primary, third: secondary }
        return { main: primary, cont: primaryContainer, contInk: primaryContainerInk, mainInk: accentText, pair: tertiary, third: secondary }
    }

    // fundo rebaixado (trilhos, campos, seletores) dentro de um cartao
    readonly property color track: Qt.rgba(bg.r, bg.g, bg.b, 0.55)
    // preenchimento de controles (botao, segmentos, opcoes): a cor do texto bem translucida, funciona sobre qualquer superficie.
    // O sistema separa por tom, nao por linha: borda so para foco, destaque e erro (end4, caelestia, DankMaterialShell, Apple)
    readonly property color fill: Qt.rgba(text.r, text.g, text.b, 0.07)
    // luz da borda de vidro (moldura e janelas flutuantes): a propria cor de destaque, clara e saturada (segue o wallpaper).
    // Branco tingido lia cinza sobre o vidro escuro; destaque sem saturacao (tema cinza) fica num branco frio
    readonly property color rimLight: accent.hslSaturation < 0.08 ? Qt.rgba(0.9, 0.92, 0.96, 1)
        : Qt.hsla(accent.hslHue, 1, 0.84, 1)
    readonly property color fillHi: Qt.rgba(text.r, text.g, text.b, 0.12)
    // vidro fosco (estilo do vidro desde 2026-11-23): superficies um pouco leitosas (puxadas para o branco), borda de luz
    // em volta toda (forte no alto a esquerda, fraca embaixo a direita) e um reflexo no ponto da borda virado para a luz
    // claro so existe com o tema ligado: sem ele a paleta fixa e escura (claro sobre fundo escuro deixava vidro e blur lavados)
    readonly property bool lightMode: Settings.themeOn && Settings.themeModeEff === "light"
    function wash(c: color, k: real): color { return Qt.rgba(c.r + (1 - c.r) * k, c.g + (1 - c.g) * k, c.b + (1 - c.b) * k, c.a) }
    // a luz do vidro na paleta: o branco do vidro (moldura, barras, pilulas e capsulas foscas) puxado para a cor de destaque. Com o
    // branco puro o vidro ficava igual em toda paleta; destaque sem saturacao (paleta neutra) fica no branco
    readonly property color glassLight: accent.hslSaturation < 0.08 ? Qt.rgba(1, 1, 1, 1)
        : Qt.hsla(accent.hslHue, Math.min(1, 0.35 + accent.hslSaturation * 0.5), lightMode ? 0.96 : 0.88, 1)
    function glow(c: color, k: real): color { return Qt.rgba(c.r + (glassLight.r - c.r) * k, c.g + (glassLight.g - c.g) * k, c.b + (glassLight.b - c.b) * k, c.a) }
    // superficie de vidro com um pouco da cor de destaque (a "surface tint" do Material 3), depois a luz leitosa do vidro
    function glassTone(c: color, a: real): color {
        const t = 0.06
        return glow(Qt.rgba(c.r + (accent.r - c.r) * t, c.g + (accent.g - c.g) * t, c.b + (accent.b - c.b) * t, a), 0.07)
    }
    readonly property color frostRim: Qt.tint(Qt.rgba(1, 1, 1, 1), Qt.rgba(rimLight.r, rimLight.g, rimLight.b, 0.25))
    readonly property color frostRimHi: Qt.rgba(frostRim.r, frostRim.g, frostRim.b, lightMode ? 0.7 : 0.40)
    // cintilos (Configuracoes > Material > Transparencia): x comprimento, y espacamento, z forca, w deslocamento em px
    readonly property vector4d glint: Qt.vector4d(Settings.glintLen, 1 / Math.max(0.2, Settings.glintFreq), Settings.glintPower, Settings.glintShift)
    readonly property real glintT: Settings.glintThick   // espessura dos cintilos (1 = a do fio de luz)
    readonly property color frostRimLo: Qt.rgba(frostRim.r, frostRim.g, frostRim.b, lightMode ? 0.24 : 0.09)
    // pilula fosca (item escolhido: lateral, segmentos, linha do launcher) e capsula (campo, grupo de controles)
    readonly property color frostPillTop: Qt.rgba(glassLight.r, glassLight.g, glassLight.b, lightMode ? 0.55 : 0.17)
    readonly property color frostPillBot: Qt.rgba(glassLight.r, glassLight.g, glassLight.b, lightMode ? 0.42 : 0.10)
    readonly property color frostCapTop: Qt.rgba(glassLight.r, glassLight.g, glassLight.b, lightMode ? 0.32 : 0.085)
    readonly property color frostCapBot: Qt.rgba(glassLight.r, glassLight.g, glassLight.b, lightMode ? 0.22 : 0.04)
    // destaque translucido (fundo de item selecionado)
    function tint(a: real): color { return Qt.rgba(accent.r, accent.g, accent.b, a) }

    // cor com a transparencia do vidro (Aparencia > Vidro); k escala a opacidade (1 = a mesma da moldura)
    // conteudo (cartoes): usa a transparencia propria quando "separar fundo e conteudo" esta ligado
    // no vidro a cor sai um pouco leitosa (wash): e o que faz o vidro parecer fosco em vez de escuro
    function glc(c: color, k: real): color { return Settings.glass ? glassTone(c, Math.min(1, Settings.glassContentEff / 100 * k)) : Qt.rgba(c.r, c.g, c.b, 1) }
    function gl(c: color, k: real): color { return Settings.glass ? glassTone(c, Math.min(1, Settings.glassOpacityEff / 100 * k)) : Qt.rgba(c.r, c.g, c.b, 1) }
}
