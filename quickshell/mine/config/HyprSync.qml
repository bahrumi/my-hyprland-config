// Passa as configuracoes de blur para o Hyprland:
//   - grava ~/.config/hypr/quickshell-blur.lua (lido no login, depois do hyprland-gui.lua)
//   - aplica ao vivo com "hyprctl eval" (valores do blur) ou "hyprctl reload" (regra de camada da moldura)
// O Hyprland so tem blur/noise GLOBAIS; por moldura so da para ligar/desligar o blur e escolher o limite de alfa.
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.services
import qs.wallpaper

Singleton {
    id: root

    readonly property string file: Quickshell.env("HOME") + "/.config/hypr/quickshell-blur.lua"

    // modo claro: o fundo desfocado escurecido e achatado (os valores pensados para o escuro) passava pelo vidro branco como um
    // cinza sujo. No claro, por cima dos valores escolhidos: mais claro, menos achatado e um pouco mais saturado (pastel)
    function blurTable(): string {
        const L = Theme.lightMode
        return "{ enabled = " + Settings.blurEnabled
            + ", size = " + Settings.blurSize
            + ", passes = " + Settings.blurPasses
            + ", noise = " + (Settings.blurNoise / 1000).toFixed(3)
            + ", contrast = " + Math.min(2, Settings.blurContrast / 100 + (L ? 0.08 : 0)).toFixed(2)
            + ", brightness = " + Math.min(2, Settings.blurBrightness / 100 + (L ? 0.12 : 0)).toFixed(2)
            + ", vibrancy = " + Math.min(1, Settings.blurVibrancy / 100 + (L ? 0.15 : 0)).toFixed(2) + " }"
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
            + (Settings.glass ? '\nhl.layer_rule({ match = { namespace = "mine-bar" }, blur = true, ignore_alpha = 0.5 })' : "")   // pilulas de vidro (o resto da barra e texto opaco ou nada)
            + '\nhl.layer_rule({ match = { namespace = "mine-power" }, no_anim = true })'   // o fundo desfocado e desenhado pelo menu (igual ao bloqueio) e anima junto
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
    // bordas ao vivo: no modo de janelas tradicionais, um fio neutro igual em todas (o foco aparece pela sombra e pelos botoes em cinza,
    // como no Windows 11 e no macOS; o contorno colorido pesava junto da barra e da sombra). Fora dele, as cores do tema
    readonly property bool borderLive: themeActive || floatOn
    function borderLua(): string {
        if (!floatOn) return themeLua()
        const c = Theme.lightMode ? "rgba(0000001f)" : "rgba(ffffff1a)"
        return 'hl.config({ general = { col = { active_border = "' + c + '", inactive_border = "' + c + '" } } })'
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
        // cores que seguem o tema (bordas, sombra "do tema") ficam fora do arquivo: o Hyprland recarrega sozinho quando ele muda, e
        // regravar a cada troca de paleta fazia um recarregamento inteiro por wallpaper (pesado, e zerava os botoes da barra). Vao
        // so ao vivo (want/sent) e voltam depois de qualquer recarregamento (onRawEvent configreloaded)
        if (Settings.antiFlash) t += 'hl.config({ decoration = { screen_shader = "' + NightLight.shaderFile + '" } })\n'
        const hc = HyprConf.lua()
        if (hc !== "") t += "-- opcoes do Hyprland (pagina Hyprland)\n" + hc + "\n"
        const anim = Motion.hyprLua()
        if (anim !== "") t += "-- animacoes das janelas (pagina Animacoes: o Hyprland segue o shell)\n" + anim + "\n"
        if (cursorLua() !== "") t += "-- cursor (pagina Sistema)\n" + cursorLua() + "\n"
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
        // modo tradicional sem sombra personalizada: a janela com foco com um pouco mais de sombra que as outras (ela fica "na
        // frente"), sem pesar; no claro, mais leve (sombra escura sobre vidro branco pesa mais)
        if (m === "" && floatOn) return Theme.lightMode ? 'hl.config({ decoration = { shadow = { color = "rgba(0000002e)", color_inactive = "rgba(00000014)" } } })'
            : 'hl.config({ decoration = { shadow = { color = "rgba(00000040)", color_inactive = "rgba(0000001a)" } } })'
        if (m === "") return ""
        const hex = (m === "theme" ? ThemeColors.hexOf(Settings.winShadowRole) : m === "custom" ? Settings.winShadowColor : "#000000").replace("#", "").slice(-6)
        const a = ("0" + Math.round(Math.max(0, Math.min(100, Settings.winShadowAlpha)) * 2.55).toString(16)).slice(-2)
        const c = "rgba(" + hex + a + ")"
        return 'hl.config({ decoration = { shadow = { color = "' + c + '", color_inactive = "' + (Settings.winShadowFocusOnly ? "rgba(00000000)" : c) + '", offset = "0 ' + Settings.winShadowOffset + '" } } })'
    }
    readonly property string shadowSig: shadowLua()
    // vidro do compositor (Liquid Glass): ao vivo, como as bordas (ver HyprConf.glassLua)
    readonly property bool liquidOn: Settings.materialEff === "liquid"
    readonly property string glassSig: HyprConf.glassLua()
    onGlassSigChanged: if (ready) timer.restart()
    property bool lastShadow: false
    onShadowSigChanged: if (ready) timer.restart()
    readonly property string cursorSig: cursorLua()
    onCursorSigChanged: if (ready) timer.restart()

    // mudancas que exigem recarregar a config (regra de camada) x mudancas ao vivo
    // limite de alfa do blur da moldura: logo abaixo da opacidade do vidro. Com 0.49 os pixels da borda (antialias, 50-85 %)
    // eram desfocados mas deixavam passar mais do fundo clareado pelo blur que o miolo: um fio claro pontilhado na borda
    readonly property real frameIgnore: Settings.glass ? Math.max(Settings.shellIgnoreAlpha / 100, Settings.glassOpacityEff / 100 - 0.06) : Settings.shellIgnoreAlpha / 100
    readonly property string ruleSig: Settings.antiFlash + "/" + Settings.frameXray + "/" + Settings.shellBlur + "/" + frameIgnore.toFixed(2) + "/" + Settings.blurManaged + "/" + floatRules() + "/" + Settings.desktopBlur + "/" + HyprConf.floatLua()   // desligar o controle tambem recarrega (volta aos valores do HyprMod)
    readonly property string blurSig: Settings.blurManaged + "/" + blurTable()
    property string lastRule: ""
    property bool ready: false

    // animacoes: aplicadas ao vivo (hyprctl eval); desligar recarrega a config (volta ao hyprland/animations.lua)
    readonly property string animSig: Motion.hyprLua()
    property bool lastAnim: false
    onAnimSigChanged: if (ready) timer.restart()

    readonly property string themeSig: borderLive + "/" + (borderLive ? borderLua() : "")
    // opcoes do Hyprland: mudar aplica ao vivo; tirar um override (restaurar) recarrega a config
    readonly property string hyprSig: JSON.stringify(HyprConf.applied) + HyprConf.monSig + JSON.stringify(Settings.hyprAutostart || [])
    property var lastHypr: ({ cfg: {}, mon: "" })
    onHyprSigChanged: if (ready) timer.restart()
    property bool lastTheme: false
    onThemeSigChanged: if (ready) timer.restart()
    onRuleSigChanged: if (ready) timer.restart()
    onBlurSigChanged: if (ready) timer.restart()

    // so depois do settings.json lido (Settings.loaded): com os padroes, o arquivo do Hyprland saia sem as suas opcoes e o boot
    // terminava com o desfoque padrao, sem o modo tradicional e com o layout dos botoes do GTK devolvido
    Component.onCompleted: if (Settings.loaded) start()
    Connections {
        target: Settings
        function onLoadedChanged() { if (Settings.loaded && !root.ready) root.start() }
    }
    function start(): void {
        lastRule = ruleSig
        lastTheme = borderLive
        lastAnim = animSig !== ""
        lastShadow = shadowSig !== ""
        lastHypr = { cfg: Object.assign({}, Settings.hyprCfg || {}), mon: HyprConf.monSig }
        writeFile()
        ready = true
        Qt.callLater(reapplyLive)   // bordas/sombra/botoes ao vivo: o arquivo nao traz mais as cores do tema
        if (needPlugin) plugins.running = true
        syncAppButtons()
        checkT.restart()
    }
    // conferencia do inicio: os recarregamentos do boot (o do arquivo, o do plugin) podem terminar com uma versao velha do arquivo, e
    // nada mais o regrava (so muda quando as opcoes mudam). Confere uma opcao que o arquivo define e, se nao bater, recarrega uma vez
    Timer {
        id: checkT
        interval: 4000
        onTriggered: {
            if (Wallpaper.busy || plugins.running) { restart(); return }
            if (Settings.blurManaged) check.running = true
        }
    }
    Process {
        id: check
        command: ["hyprctl", "-j", "getoption", "decoration:blur:noise"]
        stdout: StdioCollector {
            onStreamFinished: {
                let v = NaN
                try { v = JSON.parse(text).float } catch (e) {}
                if (!isNaN(v) && Math.abs(v - Settings.blurNoise / 1000) > 0.0005) {
                    console.warn("HyprSync: o Hyprland nao esta com o arquivo do shell (ruido " + v + "); recarregando")
                    Quickshell.execDetached(["hyprctl", "reload"])
                }
            }
        }
    }

    // so regrava quando o texto muda: cada gravacao faz o Hyprland recarregar a config inteira
    property string lastContent: ""
    function writeFile(): void {
        const t = content()
        if (t === lastContent) return
        lastContent = t
        out.setText(t)
    }
    // qualquer recarregamento (este, o manual, o de outro programa) perde o que foi aplicado ao vivo: bordas e sombra do tema e as
    // cores dos botoes da barra voltam aqui
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.reapplyLive()
            else if (event.name === "openwindow" || event.name === "movewindowv2") topT.restart()
        }
    }
    // classe e endereco da janela nova (lastIpcObject) so chegam quando o Quickshell rele a lista; a releitura do foco vem antes de a
    // janela existir para ele, e a do Settings so roda com os cantos automaticos. A dock dependia disso para listar a janela
    Timer { id: topT; interval: 60; onTriggered: Hyprland.refreshToplevels() }
    function reapplyLive(): void {
        const parts = []
        if (borderLive) parts.push(borderLua())
        if (shadowSig !== "") parts.push(shadowSig)
        parts.push(glassSig)
        if (Toggles.gameMode) parts.push(Toggles.gameLua)   // o modo jogo vive so ao vivo: uma recarga o desfaria
        const b = barsLoaded ? HyprConf.barsLive(0) : ""
        if (b !== "") parts.push(b)
        if (parts.length) Quickshell.execDetached(["hyprctl", "eval", parts.join("\n")])
    }

    // ---- janelas tradicionais (HyprConf "mine:float_all") ----
    // a regra so vale para janelas novas: ao ligar, as ja abertas tambem soltam; ao desligar, as que o modo soltou voltam ao lado a
    // lado (as que ja estavam soltas antes ficam) e as minimizadas voltam para o workspace atual
    readonly property bool floatOn: !!HyprConf.value("mine:float_all")
    property var before: null   // enderecos ja soltos ao ligar (so na memoria: depois de reiniciar o shell, desligar devolve todas)
    property bool barsLoaded: false   // plugin minebars carregado (a pagina Janelas mostra o andamento ou o problema)
    // as janelas do Hyprland ganham a barra de botoes do sistema: as do shell (Configuracoes, Aplicativos) escondem o proprio X
    readonly property bool sysBars: barsLoaded && floatOn
    property string barsMsg: ""
    property int barsGen: 0   // a cada carga do plugin (quem manda estado para ele, como a dock na lampada magica, manda de novo)
    readonly property bool barsBusy: plugins.running
    // "Cores do tema" da barra: ao vivo (restyle + bar_color), sem recarregar; reenviado depois de recarregar a config e de
    // carregar o plugin (os dois voltam as cores do arquivo)
    readonly property string barsSig: HyprConf.barsLive(0)
    // troca de paleta: na hora e suave, no tempo da fusao de cores do shell (ThemeFade)
    onBarsSigChanged: if (ready && barsLoaded && barsSig !== "") Quickshell.execDetached(["hyprctl", "eval", HyprConf.barsLive(ThemeFade.duration)])
    Timer {
        id: barsT
        interval: 800
        // o plugin recarrega a config ao carregar (HyprlandAPI::reloadConfig) sem o evento configreloaded: alem dos botoes, as
        // bordas e a sombra ao vivo voltavam as da config (contorno roxo no foco)
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }
            root.reapplyLive()
        }
    }
    // o plugin tambem carrega fora do modo tradicional quando o Liquid Glass precisa do vidro (as barras ficam desligadas: o arquivo
    // traz enabled = false por HyprConf.floatLua); sem Liquid Glass nem modo tradicional, nada o carrega
    readonly property bool needPlugin: floatOn || liquidOn
    onFloatOnChanged: if (ready) { floatT.restart(); if (floatOn) plugins.running = true }
    onLiquidOnChanged: if (ready && liquidOn && !plugins.running) plugins.running = true
    // botoes dos apps que desenham o proprio cabecalho (GTK, Electron): no modo tradicional ganham minimizar e maximizar, na
    // ordem do lado da Minebar. O valor de antes fica guardado e volta ao desligar (ou no inicio, se o shell caiu ligado)
    readonly property string appButtons: !floatOn ? "" : HyprConf.value("mine:bars_side") === "left" ? "close,minimize,maximize:appmenu" : "appmenu:minimize,maximize,close"
    onAppButtonsChanged: if (ready) syncAppButtons()
    function syncAppButtons(): void {
        Quickshell.execDetached(["sh", "-c", 'k="org.gnome.desktop.wm.preferences button-layout"; d="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell-mine"; f="$d/button-layout.antes"\n'
            + 'if [ -n "$1" ]; then [ -f "$f" ] || { mkdir -p "$d"; gsettings get $k > "$f"; }; [ "$(gsettings get $k)" = "\'$1\'" ] || gsettings set $k "\'$1\'"\n'
            + 'elif [ -f "$f" ]; then gsettings set $k "$(cat "$f")" && rm -f "$f"; fi', "sh", appButtons])
    }
    Timer { id: floatT; interval: 600; onTriggered: clients.running = true }   // depois do recarregamento com a regra nova
    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { onStreamFinished: root.applyFloat(text) }
    }
    function applyFloat(json: string): void {
        let cs = []
        try { cs = JSON.parse(json) } catch (e) { return }
        const ws = Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace ? Hyprland.focusedMonitor.activeWorkspace.id : 1
        const w = c => '"address:' + c.address + '"'
        const L = []
        if (floatOn) {
            before = cs.filter(c => c.floating).map(c => c.address)
            for (const c of cs) if (!c.floating && !c.fullscreen) L.push('hl.dispatch(hl.dsp.window.float({ action = "set", window = ' + w(c) + ' }))')
        } else {
            const keep = before || []
            for (const c of cs) {
                if (String(c.workspace ? c.workspace.name : "").startsWith("special:min"))
                    L.push('hl.dispatch(hl.dsp.window.move({ workspace = ' + ws + ', follow = false, window = ' + w(c) + ' }))')
                if (c.floating && keep.indexOf(c.address) < 0 && c.title !== "Configurações do shell")
                    L.push('hl.dispatch(hl.dsp.window.float({ action = "unset", window = ' + w(c) + ' }))')
            }
            before = null
        }
        if (L.length) Quickshell.execDetached(["hyprctl", "eval", L.join("\n")])
    }
    // compila (so quando o Hyprland muda, ~30 s) e carrega o plugin dos botoes; ao carregar ele mesmo recarrega a config do
    // Hyprland, entao a barra ja nasce com o bloco do HyprConf
    Process {
        id: plugins
        command: [Quickshell.shellPath("plugins/minebars/load.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                root.barsMsg = l[l.length - 1] || ""
                root.barsLoaded = root.barsMsg === "carregado" || l[l.length - 2] === "anterior"
                if (root.barsLoaded) { barsT.restart(); root.barsGen++ }
            }
        }
    }

    FileView { id: out; path: root.file }

    Process { id: runner }
    property var sent: ({})   // ultimo trecho enviado por parte (hyprctl eval)

    Timer {
        id: timer
        interval: 250
        onTriggered: {
            if (Wallpaper.busy) { restart(); return }   // espera a transicao do wallpaper (reconfigurar o Hyprland no meio engasga)
            root.writeFile()
            const themeOff = root.lastTheme && !root.borderLive   // desligou o tema (e o modo tradicional): volta as cores do HyprMod/Hyprland
            root.lastTheme = root.borderLive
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
                    theme: root.borderLive ? root.borderLua() : "",
                    blur: Settings.blurManaged ? "hl.config({ decoration = { blur = " + root.blurTable() + " } })" : "",
                    anim: root.animSig, shadow: root.shadowSig, glass: root.glassSig, cfg: HyprConf.configLua(), mon: HyprConf.monitorLua()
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
