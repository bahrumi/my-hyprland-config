// Exporta o tema do wallpaper para outros aplicativos: kitty, GTK e Brave.
//   kitty: grava ~/.config/kitty/themes/quickshell.conf (incluido no kitty.conf) e manda SIGUSR1 para recarregar as janelas abertas.
//   GTK: grava quickshell.css em ~/.config/gtk-3.0 e gtk-4.0 (importado pelo gtk.css) e ajusta o esquema claro/escuro.
//   Brave: grava a cor-semente na politica gerenciada (/etc/brave/policies/managed/caelestia.json, que e seu); o Brave aplica ao vivo.
//   Qt (KDE/qtengine/Kvantum-like): grava so o esquema de cores ~/.cache/quickshell-mine/qt/quickshell.colors; para os apps Qt usarem, aponte o colorScheme do qtengine para ele (arquivo seu, o shell nao mexe).
// Desligado (tema ou kitty): o arquivo fica so com um comentario e o kitty volta as cores de antes.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../apps/files/shapes.js" as Shapes
import qs.services
import qs.terminal
import qs.wallpaper

Singleton {
    id: root
    property bool ready: true
    readonly property string kittyFile: Quickshell.env("HOME") + "/.config/kitty/themes/quickshell.conf"
    readonly property bool kittyOn: Settings.themeOn && Settings.themeKitty && ThemeColors.m.primary !== undefined

    readonly property string home: Quickshell.env("HOME")
    readonly property bool gtkOn: Settings.themeOn && Settings.themeGtk && ThemeColors.m.primary !== undefined
    readonly property bool braveOn: Settings.themeOn && Settings.themeBrave && ThemeColors.m.primary !== undefined
    readonly property string bravePolicy: "/etc/brave/policies/managed/caelestia.json"

    function gtkCss(): string {
        const m = ThemeColors.m
        let t = "/* Gerado pelo Quickshell (tema do wallpaper). Nao edite a mao. */\n"
        if (!gtkOn) return t
        const d = (n, c) => "@define-color " + n + " " + c + ";\n"
        t += d("accent_color", m.primary) + d("accent_bg_color", m.primary) + d("accent_fg_color", m.onPrimary)
        t += d("destructive_color", m.error) + d("destructive_bg_color", m.error) + d("destructive_fg_color", m.onError)
        t += d("error_color", m.error) + d("error_bg_color", m.error) + d("error_fg_color", m.onError)
        t += d("window_bg_color", m.surface) + d("window_fg_color", m.onSurface)
        t += d("view_bg_color", m.surface) + d("view_fg_color", m.onSurface)
        t += d("headerbar_bg_color", m.surfaceContainer) + d("headerbar_fg_color", m.onSurface)
        t += d("headerbar_border_color", m.outlineVariant) + d("headerbar_backdrop_color", m.surface)
        t += d("card_bg_color", m.surfaceContainer) + d("card_fg_color", m.onSurface)
        t += d("dialog_bg_color", m.surfaceContainerHigh) + d("dialog_fg_color", m.onSurface)
        t += d("popover_bg_color", m.surfaceContainerHigh) + d("popover_fg_color", m.onSurface)
        t += d("sidebar_bg_color", m.surfaceContainerLow) + d("sidebar_fg_color", m.onSurface)
        t += d("sidebar_backdrop_color", m.surface) + d("sidebar_border_color", m.outlineVariant)
        t += d("secondary_sidebar_bg_color", m.surface) + d("secondary_sidebar_fg_color", m.onSurface)
        t += d("theme_selected_bg_color", m.primary) + d("theme_selected_fg_color", m.onPrimary)
        t += d("theme_bg_color", m.surface) + d("theme_fg_color", m.onSurface)
        t += d("theme_base_color", m.surface) + d("theme_text_color", m.onSurface)
        return t
    }
    readonly property bool qtOn: Settings.themeOn && Settings.themeQt && ThemeColors.m.primary !== undefined
    readonly property string qtFile: root.home + "/.cache/quickshell-mine/qt/quickshell.colors"
    function rgbOf(c): string { const q = Qt.color(c); return Math.round(q.r * 255) + "," + Math.round(q.g * 255) + "," + Math.round(q.b * 255) }
    function qtColors(): string {
        const m = ThemeColors.m
        if (!qtOn) return "# Gerado pelo Quickshell. Tema Qt desligado.\n"
        const sec = (name, bg, alt, fg, inactive, sel) => "[" + name + "]\nBackgroundAlternate=" + rgbOf(alt) + "\nBackgroundNormal=" + rgbOf(bg)
            + "\nDecorationFocus=" + rgbOf(m.primary) + "\nDecorationHover=" + rgbOf(m.primary) + "\nForegroundActive=" + rgbOf(m.primary)
            + "\nForegroundInactive=" + rgbOf(inactive) + "\nForegroundLink=" + rgbOf(m.primary) + "\nForegroundNegative=" + rgbOf(m.error)
            + "\nForegroundNeutral=" + rgbOf(m.tertiary) + "\nForegroundNormal=" + rgbOf(fg) + "\nForegroundPositive=" + rgbOf(m.secondary)
            + "\nForegroundVisited=" + rgbOf(m.tertiary) + "\n\n"
        let t = "# Gerado pelo Quickshell (tema do wallpaper). Nao edite a mao.\n"
        t += "[ColorEffects:Disabled]\nColor=" + rgbOf(m.surface) + "\nColorAmount=0.5\nColorEffect=3\nContrastAmount=0\nContrastEffect=0\nIntensityAmount=0\nIntensityEffect=0\n\n"
        t += "[ColorEffects:Inactive]\nChangeSelectionColor=true\nColor=0,0,0\nColorAmount=0.025\nColorEffect=0\nContrastAmount=0.1\nContrastEffect=0\nEnable=true\nIntensityAmount=0\nIntensityEffect=0\n\n"
        t += sec("Colors:Button", m.surfaceContainer, m.surfaceContainerHigh, m.onSurface, m.onSurfaceVariant)
        t += sec("Colors:Complementary", m.surfaceContainerLow, m.surfaceContainerLowest, m.onSurface, m.onSurfaceVariant)
        t += sec("Colors:Header", m.surfaceContainerLow, m.surfaceContainerLow, m.onSurface, m.onSurfaceVariant)
        t += sec("Colors:Selection", m.primary, m.primaryContainer, m.onPrimary, m.onPrimary)
        t += sec("Colors:Tooltip", m.surfaceContainerHigh, m.surfaceContainer, m.onSurface, m.onSurfaceVariant)
        t += sec("Colors:View", m.surface, m.surfaceContainerLow, m.onSurface, m.onSurfaceVariant)
        t += sec("Colors:Window", m.surface, m.surfaceContainerLow, m.onSurface, m.onSurfaceVariant)
        t += "[General]\nColorScheme=QuickshellMine\nName=Quickshell Mine\n\n"
        t += "[WM]\nactiveBackground=" + rgbOf(m.surfaceContainerLow) + "\nactiveForeground=" + rgbOf(m.onSurface) + "\ninactiveBackground=" + rgbOf(m.surface) + "\ninactiveForeground=" + rgbOf(m.onSurfaceVariant) + "\n"
        return t
    }
    readonly property string qtSig: qtOn + "/" + (qtOn ? qtColors() : "")
    onQtSigChanged: qtTimer.restart()
    FileView { id: qtOut; path: root.qtFile; printErrors: false }
    Process { id: qtDir; command: ["mkdir", "-p", root.home + "/.cache/quickshell-mine/qt"] }
    Timer {
        id: qtTimer
        interval: 500
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }
            qtDir.running = false; qtDir.running = true
            qtWrite.restart()
        }
    }
    Timer { id: qtWrite; interval: 250; onTriggered: qtOut.setText(root.qtColors()) }

    function braveJson(): string {
        return JSON.stringify({ BrowserThemeColor: ThemeColors.m._source ?? ThemeColors.m.primary, BrowserColorScheme: Settings.themeModeEff === "light" ? "light" : "dark" })
    }

    function kittyConf(): string {
        const m = ThemeColors.m
        let t = "# Gerado pelo Quickshell (tema do wallpaper). Nao edite a mao.\n"
        if (!kittyOn) return t
        t += "foreground " + m.onSurface + "\n"
        t += "background " + m.background + "\n"
        t += "selection_foreground " + m.onPrimaryContainer + "\n"
        t += "selection_background " + m.primaryContainer + "\n"
        t += "cursor " + m.primary + "\n"
        t += "cursor_text_color " + m.onPrimary + "\n"
        t += "url_color " + m.primary + "\n"
        t += "active_border_color " + m.primary + "\n"
        t += "inactive_border_color " + m.outlineVariant + "\n"
        t += "active_tab_foreground " + m.onPrimary + "\n"
        t += "active_tab_background " + m.primary + "\n"
        t += "inactive_tab_foreground " + m.onSurfaceVariant + "\n"
        t += "inactive_tab_background " + m.surfaceContainer + "\n"
        t += "tab_bar_background " + m.surfaceContainerLowest + "\n"
        for (let i = 0; i < 16; i++) if (m["term" + i]) t += "color" + i + " " + m["term" + i] + "\n"
        return t
    }

    readonly property string sig: kittyOn + "/" + (kittyOn ? kittyConf() : "")
    readonly property string gtkSig: gtkOn + "/" + (gtkOn ? gtkCss() : "") + Settings.themeModeEff
    readonly property string braveSig: braveOn + "/" + (braveOn ? braveJson() : "")
    onSigChanged: timer.restart()
    onGtkSigChanged: gtkTimer.restart()
    onBraveSigChanged: braveTimer.restart()
    FileView { id: out; path: root.kittyFile }
    Process { id: reload; command: ["pkill", "-USR1", "-x", "kitty"] }
    Timer {
        id: timer
        interval: 400
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }   // espera a transicao do wallpaper acabar (o recarregamento dos apps engasga a animacao)
            out.setText(root.kittyConf()); reload.running = false; reload.running = true
        }
    }

    FileView { id: gtk3; path: root.home + "/.config/gtk-3.0/quickshell.css" }
    FileView { id: gtk4; path: root.home + "/.config/gtk-4.0/quickshell.css" }
    Process { id: scheme }
    Timer {
        id: gtkTimer
        interval: 400
        property string lastScheme: ""
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }
            const css = root.gtkCss()
            gtk3.setText(css); gtk4.setText(css)
            const sc = Settings.themeModeEff === "light" ? "prefer-light" : "prefer-dark"
            if (root.gtkOn && sc !== lastScheme) {   // so quando muda: avisar a troca faz todos os apps GTK/Qt recarregarem o tema
                lastScheme = sc
                scheme.command = ["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", Settings.themeModeEff === "light" ? "prefer-light" : "prefer-dark"]
                scheme.running = false; scheme.running = true
            }
        }
    }

    Process { id: brave }   // grava no lugar (o arquivo e seu, mas a pasta e do root: setText cria arquivo temporario e falharia)
    Timer {
        id: braveTimer
        interval: 150
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }
            if (!root.braveOn) return
            // o Brave (Chromium) so aplica uma politica alterada depois de 5 s sem novas mudancas no arquivo: o atraso e dele
            brave.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh", root.braveJson(), root.bravePolicy]
            brave.running = false; brave.running = true
        }
    }

    // tema resolvido para os apps do shell que rodam em processo proprio (apps/files): so leitura do lado deles,
    // assim nao instanciam o Settings (duas escritas no settings.json) nem precisam do PaletteExtractor
    readonly property string appTheme: {
        const s = c => "" + c
        return JSON.stringify({
            v: 1, mode: Theme.lightMode ? "light" : "dark", bg: s(Theme.bg), sidebar: s(Theme.sidebar), card: s(Theme.card), cardHi: s(Theme.cardHi),
            border: s(Theme.border), text: s(Theme.text), muted: s(Theme.muted), accent: s(Theme.accent), accentText: s(Theme.accentText),
            danger: s(Theme.danger), secondary: s(Theme.secondary), tertiary: s(Theme.tertiary), primaryContainer: s(Theme.primaryContainer),
            primaryContainerInk: s(Theme.primaryContainerInk), surfaceLow: s(Theme.surfaceLow), surfaceHighest: s(Theme.surfaceHighest),
            rimLight: s(Theme.rimLight), glass: Settings.glass, material: Settings.materialEff, glassOpacity: Settings.glassOpacityEff, glassContent: Settings.glassContentEff,
            glassRim: Settings.glassRim, roundness: Settings.roundness, font: Theme.font, mono: Theme.mono, animSpeed: Motion.speed,
            terminal: Terminal.term, iconStyle: Settings.filesIconStyle,
            // a Minebar vale (modo tradicional, com a deteccao dos que desenham os proprios botoes): o Arquivos desenha a propria
            // barra com as abas, no mesmo estilo
            bars: { on: !!HyprConf.value("mine:float_all") && !!HyprConf.value("mine:bars_detect"), style: HyprConf.value("mine:bars_style") || "glass",
                    macColors: HyprConf.value("mine:bars_mac_colors") || "classic", side: HyprConf.value("mine:bars_side") || "right",
                    hover: !!HyprConf.value("mine:bars_hover"), height: Math.round(HyprConf.value("mine:bars_height") || 32) }
        })
    }
    onAppThemeChanged: appThemeT.restart()
    FileView { id: appThemeOut; path: root.home + "/.cache/quickshell-mine/theme-now.json"; printErrors: false }
    Timer {
        id: appThemeT
        interval: 400
        running: true
        onTriggered: { if (Wallpaper.busy) { restart(); return } appThemeOut.setText(root.appTheme) }
    }

    // icone do app Arquivos: a pasta do shell (mesma forma dos icones do app) no tom do destaque. O dock e o launcher usam o
    // arquivo versionado pelas cores (Icons.overrides: url nova quando o tema troca); a copia fixa no hicolor serve aos outros
    // programas (Icon=mine-files no .desktop)
    readonly property string filesIcon: {
        if (Settings.filesIconStyle === "system") return ""
        const h = c => "" + Qt.rgba(c.r, c.g, c.b, 1)
        const f = Theme.lightMode ? Qt.tint(Theme.accent, Qt.rgba(1, 1, 1, 0.1)) : Theme.accent
        // o mesmo desenho dos icones do app, no estilo escolhido (apps/files/shapes.js)
        return Shapes.appIcon(Settings.filesIconStyle, h(f), Theme.lightMode)
    }
    readonly property string filesIconFile: home + "/.cache/quickshell-mine/icons/mine-files-" + Qt.md5(filesIcon).substring(0, 10) + ".svg"
    onFilesIconChanged: filesIconT.restart()
    Process {
        id: filesIconW
        property string iconFile   // nao chame de "out": o id "out" (FileView do kitty) ganha na busca de nomes e a url virava "file://FileView..."
        onExited: Icons.overrides = Object.assign({}, Icons.overrides, { "mine-files": "file://" + filesIconW.iconFile })
    }
    Timer {
        id: filesIconT
        interval: 450
        running: true
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }
            // estilo "do sistema": o icone de gerenciador de arquivos do tema de icones instalado
            if (root.filesIcon === "") { Icons.overrides = Object.assign({}, Icons.overrides, { "mine-files": Icons.path("system-file-manager", "folder") }); return }
            filesIconW.iconFile = root.filesIconFile
            filesIconW.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" "$(dirname "$3")" && printf "%s" "$1" > "$2" && cp "$2" "$3"', "sh",
                root.filesIcon, root.filesIconFile, root.home + "/.local/share/icons/hicolor/scalable/apps/mine-files.svg"]
            filesIconW.running = false; filesIconW.running = true
        }
    }
}
