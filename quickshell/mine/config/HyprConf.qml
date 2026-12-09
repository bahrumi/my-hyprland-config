// Opcoes do Hyprland pela pagina Hyprland: so o que voce muda vira "override" (Settings.hyprCfg, chave "secao:opcao" e o valor),
// gravado pelo HyprSync em ~/.config/hypr/quickshell-blur.lua (carregado por ultimo pelo hyprland.lua) e aplicado ao vivo
// (hyprctl eval). "Restaurar" tira o override e recarrega a config (volta ao valor dos seus arquivos / HyprMod).
// Valores atuais: scripts/hyprget.py. Monitor: Settings.hyprMonitor (output, mode, scale). Apps ao iniciar: Settings.hyprAutostart.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import qs.terminal

Singleton {
    id: root
    readonly property var options: [
        { key: "general:gaps_in", group: "windows", label: "Espaço entre janelas", type: "slider", from: 0, to: 40, suffix: " px" },
        { key: "general:gaps_out", group: "windows", label: "Espaço até a borda da tela", type: "slider", from: 0, to: 60, suffix: " px" },
        // do shell (nao e opcao do Hyprland): vira regra de workspace; sem valor proprio, segue o espaco ate a borda
        { key: "mine:single_gaps_out", group: "windows", label: "Até a borda com uma janela só", type: "slider", from: 0, to: 60, suffix: " px" },
        { key: "general:gaps_workspaces", group: "windows", label: "Espaço entre workspaces", desc: "A distância que aparece ao trocar de workspace", type: "slider", from: 0, to: 200, suffix: " px" },
        { key: "general:border_size", group: "windows", label: "Espessura da borda", type: "slider", from: 0, to: 8, suffix: " px" },
        { key: "decoration:rounding", group: "windows", label: "Arredondamento", type: "slider", from: 0, to: 40, suffix: " px" },
        { key: "decoration:rounding_power", group: "windows", label: "Forma dos cantos", desc: "2 = círculo; valores maiores deixam o canto mais quadrado (squircle)", type: "slider", from: 1, to: 10, step: 0.1, float: true },
        { key: "decoration:active_opacity", group: "windows", label: "Opacidade da janela ativa", type: "slider", from: 0.3, to: 1, step: 0.01, float: true, pct: true },
        { key: "decoration:inactive_opacity", group: "windows", label: "Opacidade das outras janelas", type: "slider", from: 0.3, to: 1, step: 0.01, float: true, pct: true },
        { key: "decoration:dim_inactive", group: "shadow", label: "Escurecer as janelas sem foco", type: "switch" },
        { key: "decoration:dim_strength", group: "shadow", label: "Quanto escurecer", desc: "Das janelas sem foco", type: "slider", from: 0, to: 1, step: 0.01, float: true, pct: true, when: "decoration:dim_inactive" },
        { key: "decoration:shadow:enabled", group: "shadow", label: "Sombra nas janelas", type: "switch" },
        { key: "decoration:shadow:range", group: "shadow", label: "Tamanho da sombra", type: "slider", from: 0, to: 60, suffix: " px", when: "decoration:shadow:enabled" },
        { key: "decoration:shadow:render_power", group: "shadow", label: "Suavidade da sombra", type: "slider", from: 1, to: 4, when: "decoration:shadow:enabled" },
        { key: "general:resize_on_border", group: "shadow", label: "Redimensionar puxando a borda", type: "switch" },
        // do shell: vira uma regra "float" para todas as janelas (como no GNOME/Fedora: soltas, sem se encaixar)
        // janelas gelatina (nativo do Hyprland 0.57, decoration:wobble): a janela balanca ao ser arrastada ou redimensionada
        { key: "decoration:wobble:enabled", group: "wobble", label: "Janelas gelatina", desc: "A janela balança e se deforma ao ser arrastada ou redimensionada, como no Compiz e no Wayfire", type: "switch" },
        { key: "decoration:wobble:intensity", group: "wobble", label: "Intensidade", desc: "Quanto a janela se deforma", type: "slider", from: 0.05, to: 1, step: 0.05, float: true },
        { key: "decoration:wobble:stiffness", group: "wobble", label: "Firmeza", desc: "Mais firme volta ao lugar mais rápido", type: "slider", from: 50, to: 600, step: 10, float: true },
        { key: "decoration:wobble:damping", group: "wobble", label: "Amortecimento", desc: "Mais alto balança menos vezes antes de parar", type: "slider", from: 2, to: 40, step: 1, float: true },
        { key: "mine:genie", group: "wobble", label: "Lâmpada mágica ao minimizar", desc: "A janela escorre até o ícone dela na dock ao minimizar, e volta pelo mesmo caminho", type: "switch" },
        // barra das janelas tradicionais (plugin minebars)
        { key: "mine:bars_style", group: "bars", label: "Estilo dos botões", type: "seg", options: [["glass", "Vidro"], ["theme", "Cores do tema"], ["mac", "macOS"], ["icons", "Só ícones"]] },
        { key: "mine:bars_mac_colors", group: "bars", label: "Cores dos botões", desc: "No estilo macOS", type: "seg", options: [["classic", "Clássicas"], ["theme", "Do tema"], ["none", "Sem cor"]] },
        { key: "mine:bars_side", group: "bars", label: "Lado dos botões", type: "seg", options: [["right", "Direita"], ["left", "Esquerda"]] },
        { key: "mine:bars_detect", group: "bars", label: "Sem barra nos apps com botões próprios", desc: "Discord, VS Code, apps do GNOME, janelas sem moldura (como o jogo embutido do Godot) e outros que desenham os próprios botões ficam só com os deles", type: "switch" },
        { key: "mine:bars_app_headers", group: "bars", label: "Usar a barra do aplicativo", desc: "Para os raros que o shell não detecta: classes de janela separadas por vírgula. Os diálogos continuam com a barra do shell.", type: "text" },
        { key: "mine:bars_hover", group: "bars", label: "Botões só ao passar o mouse", desc: "A barra fica limpa até o mouse chegar nela", type: "switch" },
        { key: "mine:bars_height", group: "bars", label: "Altura da barra", type: "slider", from: 24, to: 44, suffix: " px" },
        { key: "mine:float_all", group: "layout", label: "Janelas tradicionais", desc: "Soltas como no Windows ou no GNOME, com encaixe nas bordas e botões de minimizar, maximizar e fechar. Desligar volta ao lado a lado", type: "switch" },
        { key: "general:layout", group: "layout", label: "Como as janelas se organizam", type: "seg", options: [["dwindle", "Espiral"], ["master", "Mestre"], ["scrolling", "Rolagem"]] },
        { key: "dwindle:preserve_split", group: "layout", label: "Manter a divisão ao reorganizar", desc: "No layout espiral", type: "switch" },
        { key: "dwindle:smart_split", group: "layout", label: "Divisão inteligente", desc: "No layout espiral: a nova janela vai para o lado do cursor", type: "switch" },
        { key: "dwindle:force_split", group: "layout", label: "Lado da nova janela", desc: "No layout espiral", type: "seg", options: [[0, "Automático"], [1, "Esquerda/cima"], [2, "Direita/baixo"]] },
        { key: "dwindle:default_split_ratio", group: "layout", label: "Proporção da divisão", desc: "No layout espiral; 100 % divide ao meio", type: "slider", from: 0.1, to: 1.9, step: 0.05, float: true },
        { key: "master:orientation", group: "layout", label: "Lado da janela principal", desc: "No layout mestre", type: "seg", options: [["left", "Esquerda"], ["right", "Direita"], ["top", "Cima"], ["bottom", "Baixo"], ["center", "Centro"]] },
        { key: "master:mfact", group: "layout", label: "Tamanho da janela principal", desc: "No layout mestre", type: "slider", from: 0.1, to: 0.9, step: 0.01, float: true, pct: true },
        { key: "master:new_status", group: "layout", label: "Janela nova", desc: "No layout mestre: onde ela entra", type: "seg", options: [["slave", "Ao lado"], ["master", "Vira a principal"], ["inherit", "Como a atual"]] },
        { key: "input:kb_layout", group: "keyboard", label: "Layouts do teclado", desc: "Separados por vírgula, por exemplo: br,us", type: "text" },
        { key: "input:kb_variant", group: "keyboard", label: "Variantes dos layouts", desc: "Uma por layout, por exemplo: ,intl", type: "text" },
        { key: "input:kb_options", group: "keyboard", label: "Trocar de layout com", type: "seg", options: [["", "Nada"], ["grp:alt_shift_toggle", "Alt+Shift"], ["grp:win_space_toggle", "Super+Espaço"], ["grp:caps_toggle", "Caps Lock"]] },
        { key: "input:numlock_by_default", group: "keyboard", label: "Num Lock ligado ao iniciar", type: "switch" },
        { key: "input:repeat_delay", group: "keyboard", label: "Espera para repetir a tecla", type: "slider", from: 150, to: 800, suffix: " ms" },
        { key: "input:repeat_rate", group: "keyboard", label: "Repetições por segundo", type: "slider", from: 10, to: 80 },
        { key: "input:sensitivity", group: "mouse", label: "Velocidade do mouse", desc: "De -1 (mais lenta) a 1 (mais rápida); 0 é o normal", type: "slider", from: -1, to: 1, step: 0.05, float: true },
        { key: "input:accel_profile", group: "mouse", label: "Aceleração", type: "seg", options: [["", "Padrão"], ["adaptive", "Adaptativa"], ["flat", "Desligada (linear)"]] },
        { key: "input:follow_mouse", group: "mouse", label: "Foco da janela", desc: "Ao clicar: passar o mouse por cima não tira o foco do teclado (a rolagem vai para a janela sob o cursor). O modo de janelas tradicionais usa este", type: "seg", options: [[1, "Ao passar o mouse"], [2, "Ao clicar"], [0, "Fixo"], [3, "Separado do teclado"]] },
        { key: "input:force_no_accel", group: "mouse", label: "Sem nenhuma aceleração", desc: "Entrega o movimento bruto do mouse", type: "switch" },
        { key: "input:left_handed", group: "mouse", label: "Mouse para canhotos", type: "switch" },
        { key: "input:natural_scroll", group: "mouse", label: "Rolagem natural", type: "switch" },
        { key: "misc:focus_on_activate", group: "system", label: "Apps que pedem atenção ganham o foco", type: "switch" },
        { key: "misc:vrr", group: "system", label: "Taxa variável (VRR / FreeSync)", type: "seg", options: [[0, "Desligada"], [1, "Sempre"], [2, "Só em tela cheia"]] },
        { key: "cursor:inactive_timeout", group: "system", label: "Esconder o cursor parado", desc: "Em segundos; 0 nunca esconde", type: "slider", from: 0, to: 30, suffix: " s" },
        { key: "cursor:hide_on_key_press", group: "system", label: "Esconder o cursor ao digitar", type: "switch" },
        { key: "cursor:warp_on_change_workspace", group: "system", label: "Cursor segue ao trocar de workspace", desc: "O cursor vai para a janela do novo workspace", type: "seg", options: [[0, "Não"], [1, "Sim"], [2, "Sempre"]] },
        { key: "cursor:no_warps", group: "system", label: "Cursor fica onde está ao focar janelas", desc: "Abrir ou focar uma janela (pela dock, por atalho) não leva o mouse até ela", type: "switch" },
        { key: "cursor:no_hardware_cursors", group: "system", label: "Cursor por hardware", desc: "Desligar ajuda quando o cursor some ou pisca", type: "seg", options: [[0, "Ligado"], [1, "Desligado"], [2, "Automático"]] },
        { key: "general:extend_border_grab_area", group: "shadow", label: "Área para agarrar a borda", type: "slider", from: 0, to: 40, suffix: " px", when: "general:resize_on_border" },
        { key: "general:allow_tearing", group: "system", label: "Permitir tearing", desc: "Em jogos, reduz a latência, mas pode rasgar a imagem", type: "switch" },
        { key: "misc:enable_swallow", group: "system", label: "Terminal some ao abrir um app", desc: "O terminal volta quando o app fecha (swallow)", type: "switch" },
        { key: "misc:animate_manual_resizes", group: "system", label: "Animar ao redimensionar com o mouse", type: "switch" },
        { key: "misc:close_special_on_empty", group: "system", label: "Fechar o workspace especial quando esvaziar", type: "switch" },
        { key: "misc:disable_hyprland_logo", group: "system", label: "Esconder o logo do Hyprland", type: "switch" },
        { key: "misc:disable_splash_rendering", group: "system", label: "Esconder a frase de abertura", type: "switch" },
        { key: "misc:mouse_move_enables_dpms", group: "system", label: "Mexer o mouse acorda a tela", type: "switch" },
        { key: "misc:key_press_enables_dpms", group: "system", label: "Apertar uma tecla acorda a tela", type: "switch" },
        { key: "misc:middle_click_paste", group: "mouse", label: "Colar com o botão do meio", type: "switch" },
        { key: "xwayland:force_zero_scaling", group: "system", label: "Apps X11 nítidos", desc: "Evita o borrão de escala nos apps X11; eles podem ficar menores", type: "switch" },
        { key: "group:auto_group", group: "layout", label: "Agrupar janelas arrastadas sobre outra", type: "switch" },
        { key: "binds:workspace_back_and_forth", group: "layout", label: "Repetir o atalho volta ao workspace anterior", desc: "Apertar o atalho do workspace atual leva ao último que você usou", type: "switch" },
        { key: "binds:allow_workspace_cycles", group: "layout", label: "Permitir ciclo entre workspaces", type: "switch" },
        { key: "render:direct_scanout", group: "system", label: "Tela cheia direta", desc: "Direct scanout: o jogo ou vídeo vai direto à tela, sem composição", type: "seg", options: [[0, "Não"], [1, "Sim"], [2, "Automático"]] },
        { key: "animations:enabled", group: "system", label: "Animações das janelas", desc: "As do shell ficam na página Animações", type: "switch" }
    ]
    function opt(key) { return options.find(o => o.key === key) ?? null }
    readonly property var cfg: Settings.hyprCfg || ({})
    // canto da janela concentrico com o da moldura (canto - espaco ate a borda), salvo no modo "cada canto" do arredondamento
    readonly property int windowRound: Math.max(0, Settings.cornerRadius - (Number(value("general:gaps_out")) || 0))
    readonly property var applied: { const c = Object.assign({}, cfg); if (!Settings.roundCustom) c["decoration:rounding"] = windowRound; return c }
    property var cur: ({})            // valores lidos do Hyprland
    property var monitors: []
    // padroes das opcoes proprias (mine:*) que nao vem do Hyprland
    readonly property var mineDefaults: ({ "mine:bars_detect": true, "mine:genie": true, "mine:bars_app_headers": "Chatgpt, com.anthropic.Claude, org.gnome.FileRoller", "mine:bars_mac_colors": "classic", "mine:bars_style": "glass", "mine:bars_side": "right", "mine:bars_hover": false, "mine:bars_height": 32 })
    function value(key) {
        if (key === "decoration:rounding" && !Settings.roundCustom) return windowRound
        if (cfg[key] === undefined && mineDefaults[key] !== undefined) return mineDefaults[key]
        if (cfg[key] !== undefined) return cfg[key]
        if (key === "mine:single_gaps_out") return value("general:gaps_out")
        return cur[key]
    }
    function overridden(key) { return cfg[key] !== undefined }
    function set(key, v) { const c = Object.assign({}, cfg); c[key] = v; Settings.hyprCfg = c }
    function reset(key) { const c = Object.assign({}, cfg); delete c[key]; Settings.hyprCfg = c }
    function resetAll() { Settings.hyprCfg = ({}); Settings.hyprMonitor = ({}); Settings.hyprMonitors = ({}) }

    // ---- Lua para o quickshell-blur.lua / hyprctl eval ----
    function luaVal(v) {
        if (typeof v === "boolean") return v ? "true" : "false"
        if (typeof v === "number") return String(Math.round(v * 1000) / 1000)
        return '"' + String(v).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"'
    }
    function tableOf(map) {
        const t = {}
        for (const k in map) {
            if (!opt(k) || k.startsWith("mine:")) continue
            const path = k.split(":")
            let o = t
            for (let i = 0; i < path.length - 1; i++) { o[path[i]] = o[path[i]] ?? {}; o = o[path[i]] }
            o[path[path.length - 1]] = map[k]
        }
        const ser = o => "{ " + Object.keys(o).map(k => k + " = " + (typeof o[k] === "object" ? ser(o[k]) : luaVal(o[k]))).join(", ") + " }"
        return Object.keys(t).length ? ser(t) : ""
    }
    function configLua() { const t = tableOf(applied); return t ? "hl.config(" + t + ")" : "" }
    // assinatura dos overrides de monitor (o antigo, de um monitor so, e o novo, por monitor)
    readonly property string monSig: JSON.stringify(Settings.hyprMonitor || {}) + JSON.stringify(Settings.hyprMonitors || {})
    readonly property bool monEmpty: monSig === "{}{}"
    function monitorLua() {
        const legacy = Settings.hyprMonitor || {}, map = Settings.hyprMonitors || {}
        const all = {}
        if (legacy.output) all[legacy.output] = { mode: legacy.mode, scale: legacy.scale, transform: legacy.transform }
        for (const k of Object.keys(map)) all[k] = Object.assign({}, all[k] || {}, map[k])
        const lines = []
        for (const name of Object.keys(all)) {
            const m = all[name]
            const cur = monitors.find(x => x.name === name) ?? {}
            const px = m.x !== undefined ? m.x : cur.x, py = m.y !== undefined ? m.y : cur.y
            lines.push('hl.monitor({ output = ' + luaVal(name) + ', mode = ' + luaVal(m.mode || cur.mode || "preferred")
                + ', position = ' + luaVal(px !== undefined ? Math.round(px) + "x" + Math.round(py) : "auto") + ', scale = ' + luaVal(m.scale || cur.scale || 1)
                + (m.transform !== undefined ? ', transform = ' + Math.round(m.transform) : (cur.transform ? ', transform = ' + cur.transform : '')) + ' })')
        }
        return lines.join("\n")
    }
    function autostartLua() {
        const l = (Settings.list(Settings.hyprAutostart)).filter(x => x && x.trim())
        if (!l.length) return ""
        return 'hl.on("hyprland.start", function()\n' + l.map(c => '    hl.exec_cmd(' + luaVal(c.trim()) + ')').join("\n") + '\nend)'
    }
    // opacidade das janelas: muitas configs (a do end4, a sua) tem uma regra "opacity = X override" para todas as janelas,
    // que ignora decoration:active_opacity. Por isso o valor escolhido vira uma regra tambem, carregada depois das suas.
    // As janelas do proprio shell ficam fora: elas seguem o Vidro (Aparencia), nao a opacidade dos apps.
    function opacityLua() {
        const ka = "decoration:active_opacity", ki = "decoration:inactive_opacity"
        const shell = 'hl.window_rule({ match = { class = "org.quickshell" }, opacity = "1 override 1 override" })'
        if (cfg[ka] === undefined && cfg[ki] === undefined) return shell
        const a = cfg[ka] ?? cur[ka] ?? 1, i = cfg[ki] ?? a
        return 'hl.window_rule({ match = { fullscreen = false }, opacity = "' + luaVal(a) + ' override ' + luaVal(i) + ' override" })\n' + shell
    }
    // espaco ate a borda: muitas configs (a do end4, a sua) tem regras de workspace "uma janela so" com gaps_out
    // proprio (w[tv1], f[1]), que passavam por cima do valor escolhido. Viram regras tambem, carregadas depois.
    function gapsLua() {
        const kg = "general:gaps_out", ks = "mine:single_gaps_out"
        if (cfg[kg] === undefined && cfg[ks] === undefined) return ""
        const v = luaVal(value(ks))
        return ["w[tv1]s[false]", "f[1]s[false]"].map(w => 'hl.workspace_rule({ workspace = "' + w + '", gaps_out = ' + v + ' })').join("\n")
    }
    // janelas soltas: toda janela nova abre flutuando (Super+V continua alternando cada uma)
    // e quem abre quase do tamanho da tela (navegador, editores: lembram o tamanho de quando estavam encaixados) vira uma
    // janela normal, ~62% x 70% da tela e centralizada, como no Windows/Fedora; as pequenas (dialogos, calculadora) ficam como vieram.
    // Navegadores abrem maiores (82% x 86%, pedido do usuario); as janelas pequenas deles (login, picture-in-picture) ficam como vieram
    // janelas tradicionais: todas soltas (regra + tamanho de janela ao abrir), encaixe nas bordas e a barra do plugin minebars (plugins/minebars)
    // so com os botoes. Desligado, o bloco do plugin (se carregado) so desliga as barras
    function floatLua() {
        if (!value("mine:float_all")) return barsLua(false)
        return 'hl.window_rule({ name = "mine-float-all", match = { class = ".*" }, float = true })\n'
            + 'local mineBrowsers = { "brave", "firefox", "chromium", "google-chrome", "zen", "librewolf", "vivaldi", "microsoft-edge", "opera", "floorp", "thorium", "waterfox" }\n'
            + 'hl.on("window.open", function(w)\n'
            + '    if not w or not w.floating or w.fullscreen ~= 0 or not w.monitor then return end\n'
            + '    local m = w.monitor\n'
            + '    local c = string.lower(w.class or "")\n'
            + '    for _, k in ipairs(mineBrowsers) do\n'
            + '        if string.find(c, k, 1, true) then\n'
            + '            if w.size.x < m.width * 0.45 and w.size.y < m.height * 0.45 then return end\n'
            + '            hl.dispatch(hl.dsp.window.resize({ x = math.floor(m.width * 0.82), y = math.floor(m.height * 0.86), window = w }))\n'
            + '            hl.dispatch(hl.dsp.window.center({ window = w }))\n'
            + '            return\n'
            + '        end\n'
            + '    end\n'
            + '    if w.size.x < m.width * 0.8 and w.size.y < m.height * 0.8 then return end\n'
            + '    hl.dispatch(hl.dsp.window.resize({ x = math.floor(m.width * 0.62), y = math.floor(m.height * 0.7), window = w }))\n'
            + '    hl.dispatch(hl.dsp.window.center({ window = w }))\n'
            + 'end)\n'
            + 'hl.config({ general = { snap = { enabled = true, window_gap = 12, monitor_gap = 12 } } })\n'
            // foco pelo clique, como num desktop tradicional (passar o mouse por cima nao tira o foco do teclado); se a pessoa escolheu
            // outro em Mouse, vale o dela
            + (cfg["input:follow_mouse"] === undefined ? 'hl.config({ input = { follow_mouse = 2 } })\n' : '')
            + barsLua(true)
    }
    // barra do plugin proprio (plugins/minebars, derivado do hyprbars) sem o titulo, so com os botoes (da direita para a esquerda:
    // fechar, maximizar, minimizar). Cada janela maximizada continua solta e guarda sua geometria.
    readonly property string maxCmd: "hyprctl eval 'hl.plugin.minebars.maximize()'"
    function barsLua(on) {
        const off = "if hl.plugin and hl.plugin.hyprbars then\n    hl.config({ plugin = { hyprbars = { enabled = false } } })\nend\n"
        const g = off + "if hl.plugin and hl.plugin.minebars then\n"
        if (!on) return g + "    hl.config({ plugin = { minebars = { enabled = false } } })\nend"
        // Classes literais: o usuario pode colar IDs com pontos, espacos ou outros caracteres de regexp.
        const ids = String(value("mine:bars_app_headers") ?? "").split(",").map(s => s.trim()).filter(s => s && !/[\x00-\x1f\x7f]/.test(s))
        const patterns = [...new Set(ids)].map(s => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"))
        const headers = patterns.length ? '    hl.window_rule({ name = "mine-app-headers", match = { class = ' + luaVal("^(" + patterns.join("|") + ")$") + ' }, ["minebars:no_bar"] = "main" })\n' : ""
        // estilos: vidro (neutro claro/escuro), cores do tema (as cores entram ao vivo pelo barsLive, sem recarregar), macOS
        // (vermelho/amarelo/verde, icone so ao passar o mouse) e so icones (sem circulo). Esquerda segue a ordem do macOS
        const style = value("mine:bars_style"), left = value("mine:bars_side") === "left", h = Math.round(value("mine:bars_height"))
        const L = Theme.lightMode, mac = style === "mac", icons = style === "icons", plain = mac && value("mine:bars_mac_colors") === "none"
        // com o Liquid Glass a barra quase some (alfa ~18%): o vidro do compositor passa por baixo, sem escurecer nem clarear
        const lq = Settings.materialEff === "liquid"
        const bar = lq ? (L ? "rgba(f6f7f92e)" : "rgba(14141a2e)") : (L ? "rgba(f6f7f9b3)" : "rgba(14141a80)"), btn = L ? "rgba(0000001a)" : "rgba(ffffff21)", ink = L ? "rgb(2a2a2e)" : "rgb(ececf0)"
        const size = mac ? Math.round(h * 0.42) : Math.round(h * 0.56)
        const b = (icon, cmd, bg, fg) => '    hl.plugin.minebars.add_button({ bg_color = "' + (icons ? "rgba(00000000)" : bg) + '", fg_color = "' + fg + '", size = ' + size
            + ', icon = "' + icon + '", action = [[' + cmd + ']] })\n'
        // macOS: cores classicas no arquivo; "Do tema" troca ao vivo (barsLive), "Sem cor" usa o circulo neutro
        const tint = c => mac && !plain ? c : btn, mink = c => mac && !plain ? c : ink
        const close = b("\u{F0156}", "hyprctl dispatch 'hl.dsp.window.close()'", tint("rgb(ff5f57)"), mink("rgba(4d000099)"))
        const max = b("\u{F0293}", maxCmd, tint("rgb(28c840)"), mink("rgba(00330099)"))
        // minimizar pelo plugin: com a lampada magica, a janela escorre ate o icone da dock antes de ir para o special:min
        const min = b("\u{F05B0}", "hyprctl eval 'hl.plugin.minebars.minimize()'", tint("rgb(febc2e)"), mink("rgba(5a3a0099)"))
        return g + headers + '    hl.config({ plugin = { minebars = { enabled = true, bar_height = ' + h + ', bar_color = "' + bar + '", bar_blur = true, bar_title_enabled = false,'
            + ' bar_part_of_window = true, bar_precedence_over_border = true, bar_buttons_alignment = "' + (left ? "left" : "right") + '", bar_padding = 10,'
            + ' bar_button_padding = ' + (mac ? 7 : 8) + ', icon_on_hover = ' + mac + ', buttons_on_hover = ' + !!value("mine:bars_hover") + ','
            + ' bar_text_font = "JetBrainsMono Nerd Font Propo", bar_text_size = ' + (mac ? 8 : 11) + ', on_double_click = [[' + maxCmd + ']],'
            + ' genie = ' + !!value("mine:genie") + ', detect_csd = ' + !!value("mine:bars_detect")
            // janela sem foco: botoes em cinza (como no macOS), o foco fica visivel sem contorno colorido. Nao no "so icones" (sem circulo)
            + (icons ? '' : ', inactive_button_color = "' + (L ? "rgba(00000026)" : "rgba(ffffff2e)") + '"') + ' } } })\n'
            + close + (left ? min + max : max + min)
            + `    if hl.plugin.minebars.maximize then
        local ok, vars = pcall(require, "variables")
        local function bindMax(key)
            if type(key) == "table" then
                for _, k in pairs(key) do bindMax(k) end
            elseif type(key) == "string" and key:match("%S") then
                hl.unbind(key)
                hl.bind(key, function() hl.plugin.minebars.maximize() end)
            end
        end
        if ok and type(vars) == "table" then bindMax(vars.kbWindowBorderedFullscreen) end
    end
end`
    }
    // vidro do compositor (plugin minebars, glass.cpp): so no Liquid Glass; o tom segue o tema efetivo do shell. Nao vai no arquivo
    // (mudar de material nao recarrega a config): vai ao vivo pelo HyprSync e volta a cada recarga/carga do plugin (reapplyLive)
    function glassLua() {
        // no Liquid Glass o vidro vai tambem na moldura, nas barras e nos cartoes delas (camadas do shell)
        const on = Settings.materialEff === "liquid"
        // o vidro na paleta: a tinta e o fundo do tema puxado para a cor principal (a "surface tint" do Material 3) e a linha da borda
        // e a cor principal clareada; sem isso o tom era um cinza fixo e o vidro quase nao mudava com o wallpaper
        const lt = Theme.lightMode
        const mix = (a, b, k) => Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1)
        const hex8 = (c, a) => [c.r, c.g, c.b, a].map(v => ("0" + Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)).slice(-2)).join("")
        const tint = hex8(mix(Theme.bg, Theme.primary, lt ? 0.10 : 0.16), lt ? 0.42 : 0.34)
        const rim = hex8(mix(Theme.primary, Qt.rgba(1, 1, 1, 1), lt ? 0.15 : 0.55), lt ? 0.45 : 0.6)
        return 'if hl.plugin and hl.plugin.minebars then\n    hl.config({ plugin = { minebars = { glass_enabled = ' + on
            + ', glass_tint = "' + tint + '", glass_rim_color = "' + rim + '"'
            + ', glass_theme = "' + (Theme.lightMode ? "light" : "dark") + '", glass_layers = "' + (on ? "mine-frame,mine-bar,mine-popup" : "") + '"'
            + ', glass_blur = ' + (Settings.liquidBlur / 100).toFixed(2) + ', glass_refraction = ' + (Settings.liquidDistort / 50).toFixed(2)
            + ', glass_window_boost = ' + (Settings.liquidWindowDistort / 100).toFixed(2) + ', glass_rim = ' + (Settings.liquidRim / 100).toFixed(2) + ' } } })\nend'
    }
    // "Cores do tema": botoes e barra na paleta do wallpaper, aplicados ao vivo (hyprctl eval, HyprSync) a cada troca de cores
    // macOS "Do tema": cada botao num tom da paleta (fechar = erro, maximizar = principal, minimizar = terciario), pela ordem em que
    // foram adicionados (fechar e o 1; a esquerda vem minimizar e depois maximizar)
    // dur (ms): a troca anda suave nesse tempo (troca de paleta, junto com a fusao do shell); 0 = na hora (depois de recarregar)
    function barsLive(dur) {
        const d = dur > 0 ? ', duration = ' + Math.round(dur) : ""
        const style = value("mine:bars_style"), macTheme = style === "mac" && value("mine:bars_mac_colors") === "theme"
        if (!value("mine:float_all") || (style !== "theme" && !macTheme) || !ThemeColors.t || ThemeColors.t.primary === undefined) return ""
        const hx = (id, a) => "rgba(" + ThemeColors.hexOf(id).replace("#", "") + ("0" + Math.round(a * 255).toString(16)).slice(-2) + ")"
        const g = 'if hl.plugin and hl.plugin.minebars then\n'
        if (macTheme) {
            const left = value("mine:bars_side") === "left"
            const one = (i, id) => '    hl.plugin.minebars.restyle({ index = ' + i + ', bg_color = "' + hx(id, 1) + '", fg_color = "rgba(00000088)"' + d + ' })\n'
            return g + one(1, "error") + one(2, left ? "tertiary" : "primary") + one(3, left ? "primary" : "tertiary") + 'end'
        }
        return g
            + '    hl.plugin.minebars.restyle({ bg_color = "' + hx("primaryContainer", 0.9) + '", fg_color = "' + hx("onPrimaryContainer", 1) + '"' + d + ' })\n'
            + '    hl.config({ plugin = { minebars = { bar_color = "' + hx("surface", Settings.materialEff === "liquid" ? 0.18 : 0.55) + '" } } })\n'
            + 'end'
    }
    // sombra das janelas: a cor padrao do Hyprland (ee1a1a1a) e pesada; uma sombra preta bem translucida da profundidade sem sujar (como em end4/caelestia)
    function shadowLua() { return cfg["decoration:shadow:enabled"] === true ? 'hl.config({ decoration = { shadow = { color = "rgba(00000040)", color_inactive = "rgba(00000024)" } } })' : "" }
    function lua() { return [configLua(), shadowLua(), opacityLua(), gapsLua(), floatLua(), monitorLua(), autostartLua()].filter(x => x).join("\n") }

    // ---- leitura dos valores atuais ----
    readonly property string script: Quickshell.shellPath("scripts/hyprget.py")
    function refresh() { proc.running = false; proc.running = true }
    Process {
        id: proc
        command: ["python3", root.script].concat(root.options.map(o => o.key).filter(k => !k.startsWith("mine:")))
        stdout: StdioCollector { onStreamFinished: { try { const d = JSON.parse(text); root.monitors = d._monitors || []; delete d._monitors; root.cur = d } catch (e) {} } }
    }
}
