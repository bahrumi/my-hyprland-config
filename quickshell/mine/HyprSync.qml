// Passa as configuracoes de blur para o Hyprland:
//   - grava ~/.config/hypr/quickshell-blur.lua (lido no login, depois do hyprland-gui.lua)
//   - aplica ao vivo com "hyprctl eval" (valores do blur) ou "hyprctl reload" (regra de camada da moldura)
// O Hyprland so tem blur/noise GLOBAIS; por moldura so da para ligar/desligar o blur e escolher o limite de alfa.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string file: Quickshell.env("HOME") + "/.config/hypr/quickshell-blur.lua"

    function blurTable(): string {
        return "{ enabled = " + Settings.blurEnabled
            + ", size = " + Settings.blurSize
            + ", passes = " + Settings.blurPasses
            + ", noise = " + (Settings.blurNoise / 1000).toFixed(3)
            + ", contrast = " + (Settings.blurContrast / 100).toFixed(2)
            + ", brightness = " + (Settings.blurBrightness / 100).toFixed(2)
            + ", vibrancy = " + (Settings.blurVibrancy / 100).toFixed(2) + " }"
    }
    // blur da moldura e das janelas de vidro do shell (configuracoes, launcher, senha do polkit, editor de foto); o launcher tambem sem animacao propria do Hyprland
    function ruleLine(): string {
        const tail = ", blur = " + Settings.shellBlur + ", ignore_alpha = " + root.frameIgnore.toFixed(2) + " })"
        return ["mine-frame", "mine-settings", "mine-launcher", "mine-launcher-docked", "mine-polkit", "mine-photo", "mine-switcher"].map(n => 'hl.layer_rule({ match = { namespace = "' + n + '" }' + tail).join("\n")
            // moldura (com os paineis dentro) em "xray": desfoca o wallpaper ja em cache em vez de refazer o desfoque da tela inteira a
            // cada coisa que se mexe atras dela (medido: GPU parada de 78 % a 315 MHz para 5 %); sobre janelas mostra o wallpaper
            + (Settings.frameXray ? '\nhl.layer_rule({ match = { namespace = "mine-frame" }, xray = true })' : '')
            + '\nhl.layer_rule({ match = { namespace = "mine-launcher-docked" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-notifications" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-settings" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-power" }, blur = true, ignore_alpha = 0.0 })'
            + (Settings.glass ? '\nhl.layer_rule({ match = { namespace = "mine-bar" }, blur = true, ignore_alpha = 0.5 })' : "")   // pilulas de vidro (o resto da barra e texto opaco ou nada)
            + '\nhl.layer_rule({ match = { namespace = "mine-power" }, animation = "fade" })'   // o desfoque (do Hyprland) entra e sai em fade; sem animacao ele aparecia e sumia de uma vez
            + '\nhl.layer_rule({ match = { namespace = "mine-lock-preview" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-home" }, no_anim = true })'
            + (Settings.desktopBlur ? '\nhl.layer_rule({ match = { namespace = "mine-desktop" }, blur = true, ignore_alpha = 0.3 })' : "")
            + '\nhl.layer_rule({ match = { namespace = "mine-desktop" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-wallpaper-picker" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-osd" }, blur = true, ignore_alpha = 0.3 })'
            + '\nhl.layer_rule({ match = { namespace = "mine-osd" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-popup" }, blur = true, ignore_alpha = 0.3 })'
            + '\nhl.layer_rule({ match = { namespace = "mine-popup" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-region" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-overlay" }, no_anim = true })'
            + '\nhl.layer_rule({ match = { namespace = "mine-shelf" }, blur = true, ignore_alpha = 0.3 })'
            + '\nhl.window_rule({ match = { title = "^Configurações do shell$" }, float = true, size = "1160 800", center = true })'
            + floatRules()
    }
    // paineis soltos (fora da moldura) tem fundo proprio: ganham o blur do Hyprland so nesse modo
    function floatRules(): string {
        const r = []
        if (!Settings.homeDocked) r.push("mine-home")
        if (!Settings.wpPickerDocked) r.push("mine-wallpaper-picker")
        if (!Settings.notifDocked) r.push("mine-notifications")
        return r.map(n => '\nhl.layer_rule({ match = { namespace = "' + n + '" }, blur = true, ignore_alpha = 0.3 })').join("")
    }
    // bordas das janelas com as cores do tema do wallpaper (so quando ligado)
    readonly property bool themeActive: Settings.themeOn && Settings.themeBorders
    function rgb(id: string): string { return "rgb(" + ThemeColors.hexOf(id).replace("#", "") + ")" }
    function rgba(id: string, pct: int): string {
        if (pct >= 100) return rgb(id)
        return "rgba(" + ThemeColors.hexOf(id).replace("#", "") + ("0" + Math.round(Math.max(0, pct) * 2.55).toString(16)).slice(-2) + ")"
    }
    function themeLua(): string {
        const a = rgba(Settings.themeBorderA, Settings.themeBorderAlpha)
        const act = Settings.themeBorderB !== "" ? '{ colors = { "' + a + '", "' + rgba(Settings.themeBorderB, Settings.themeBorderAlpha) + '" }, angle = ' + Settings.themeBorderAngle + ' }' : '"' + a + '"'
        return 'hl.config({ general = { col = { active_border = ' + act + ', inactive_border = "' + rgba(Settings.themeBorderIn, Settings.themeBorderInAlpha) + '" } } })'
    }
    function content(): string {
        let t = "-- Gerado pelo Quickshell (pagina Blur da janela de configuracoes). Nao edite a mao.\n"
        if (Settings.blurManaged)
            t += "hl.config({ decoration = { blur = " + blurTable() + " } })\n"
        t += ruleLine() + "\n"
        if (themeActive) t += themeLua() + "\n"
        if (Settings.antiFlash) t += 'hl.config({ decoration = { screen_shader = "' + NightLight.shaderFile + '" } })\n'
        const hc = HyprConf.lua()
        if (hc !== "") t += "-- opcoes do Hyprland (pagina Hyprland)\n" + hc + "\n"
        const anim = Motion.hyprLua()
        if (anim !== "") t += "-- animacoes das janelas (pagina Animacoes: o Hyprland segue o shell)\n" + anim + "\n"
        if (cursorLua() !== "") t += "-- cursor (pagina Sistema)\n" + cursorLua() + "\n"
        if (shadowLua() !== "") t += "-- sombra das janelas (pagina Aparencia)\n" + shadowLua() + "\n"
        return t
    }
    // cursor escolhido na pagina Sistema: variaveis para os apps que abrirem e o setcursor ao entrar (depois dos seus)
    function cursorLua(): string {
        const c = Settings.sysCursor, n = Settings.sysCursorSize
        if (c === "" || !/^[A-Za-z0-9._+-]+$/.test(c)) return ""
        return ["XCURSOR_THEME", "HYPRCURSOR_THEME"].map(k => 'hl.env("' + k + '", "' + c + '")').join("\n") + "\n"
            + ["XCURSOR_SIZE", "HYPRCURSOR_SIZE"].map(k => 'hl.env("' + k + '", "' + n + '")').join("\n") + "\n"
            + 'hl.on("hyprland.start", function() hl.exec_cmd("hyprctl setcursor ' + c + ' ' + n + '") end)'
    }
    // sombra/brilho das janelas: cor (preta, do tema ou escolhida) com transparencia, so na janela em foco, deslocamento
    function shadowLua(): string {
        const m = Settings.winShadowMode
        if (m === "") return ""
        const hex = (m === "theme" ? ThemeColors.hexOf(Settings.winShadowRole) : m === "custom" ? Settings.winShadowColor : "#000000").replace("#", "").slice(-6)
        const a = ("0" + Math.round(Math.max(0, Math.min(100, Settings.winShadowAlpha)) * 2.55).toString(16)).slice(-2)
        const c = "rgba(" + hex + a + ")"
        return 'hl.config({ decoration = { shadow = { color = "' + c + '", color_inactive = "' + (Settings.winShadowFocusOnly ? "rgba(00000000)" : c) + '", offset = "0 ' + Settings.winShadowOffset + '" } } })'
    }
    readonly property string shadowSig: shadowLua()
    property bool lastShadow: false
    onShadowSigChanged: if (ready) timer.restart()
    readonly property string cursorSig: cursorLua()
    onCursorSigChanged: if (ready) timer.restart()

    // mudancas que exigem recarregar a config (regra de camada) x mudancas ao vivo
    // limite de alfa do blur da moldura: logo abaixo da opacidade do vidro. Com 0.49 os pixels da borda (antialias, 50-85 %)
    // eram desfocados mas deixavam passar mais do fundo clareado pelo blur que o miolo: um fio claro pontilhado na borda
    readonly property real frameIgnore: Settings.glass ? Math.max(Settings.shellIgnoreAlpha / 100, Settings.glassOpacityEff / 100 - 0.06) : Settings.shellIgnoreAlpha / 100
    readonly property string ruleSig: Settings.frameXray + "/" + Settings.shellBlur + "/" + frameIgnore.toFixed(2) + "/" + Settings.blurManaged + "/" + floatRules() + "/" + Settings.desktopBlur + "/" + HyprConf.floatLua()   // desligar o controle tambem recarrega (volta aos valores do HyprMod)
    readonly property string blurSig: Settings.blurManaged + "/" + blurTable()
    property string lastRule: ""
    property bool ready: false

    // animacoes: aplicadas ao vivo (hyprctl eval); desligar recarrega a config (volta ao hyprland/animations.lua)
    readonly property string animSig: Motion.hyprLua()
    property bool lastAnim: false
    onAnimSigChanged: if (ready) timer.restart()

    readonly property string themeSig: themeActive + "/" + (themeActive ? themeLua() : "")
    // opcoes do Hyprland: mudar aplica ao vivo; tirar um override (restaurar) recarrega a config
    readonly property string hyprSig: JSON.stringify(HyprConf.applied) + HyprConf.monSig + JSON.stringify(Settings.hyprAutostart || [])
    property var lastHypr: ({ cfg: {}, mon: "" })
    onHyprSigChanged: if (ready) timer.restart()
    property bool lastTheme: false
    onThemeSigChanged: if (ready) timer.restart()
    onRuleSigChanged: if (ready) timer.restart()
    onBlurSigChanged: if (ready) timer.restart()

    Component.onCompleted: {
        lastRule = ruleSig
        lastTheme = themeActive
        lastAnim = animSig !== ""
        lastShadow = shadowSig !== ""
        lastHypr = { cfg: Object.assign({}, Settings.hyprCfg || {}), mon: HyprConf.monSig }
        out.setText(content())
        ready = true
    }

    FileView { id: out; path: root.file }

    Process { id: runner }
    property var sent: ({})   // ultimo trecho enviado por parte (hyprctl eval)

    Timer {
        id: timer
        interval: 250
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }   // espera a transicao do wallpaper (reconfigurar o Hyprland no meio engasga)
            out.setText(root.content())
            const themeOff = root.lastTheme && !root.themeActive   // desligou o tema: volta as cores do HyprMod/Hyprland
            root.lastTheme = root.themeActive
            const shadowOff = root.lastShadow && root.shadowSig === ""   // voltou para a cor da sua config: recarrega
            root.lastShadow = root.shadowSig !== ""
            const animOff = root.lastAnim && root.animSig === ""
            root.lastAnim = root.animSig !== ""
            const prevCfg = root.lastHypr.cfg, nowCfg = Settings.hyprCfg || {}
            const hyprRemoved = Object.keys(prevCfg).some(k => nowCfg[k] === undefined) || (root.lastHypr.mon !== "{}{}" && HyprConf.monEmpty)
            root.lastHypr = { cfg: Object.assign({}, nowCfg), mon: HyprConf.monSig }
            if (root.ruleSig !== root.lastRule || themeOff || animOff || hyprRemoved || shadowOff) {
                root.lastRule = root.ruleSig
                runner.command = ["hyprctl", "reload"]
                runner.running = true
                root.sent = ({})
            } else {
                // so o que mudou desde o ultimo envio: na troca de tema so as cores mudam, e reaplicar blur, animacoes, ajustes e
                // monitores a cada vez fazia o Hyprland reconfigurar tudo (um quadro lento logo depois da troca de cores)
                const want = {
                    theme: root.themeActive ? root.themeLua() : "",
                    blur: Settings.blurManaged ? "hl.config({ decoration = { blur = " + root.blurTable() + " } })" : "",
                    anim: root.animSig, shadow: root.shadowSig, cfg: HyprConf.configLua(), mon: HyprConf.monitorLua()
                }
                const parts = []
                for (const k in want) if (want[k] !== "" && want[k] !== root.sent[k]) parts.push(want[k])
                root.sent = want
                if (parts.length) {
                    runner.command = ["hyprctl", "eval", parts.join("\n")]
                    runner.running = true
                }
            }
        }
    }
}
