// Area de trabalho: catalogo de widgets, edicao do layout e presets (o visual inteiro salvo com um nome).
// Os widgets ficam em Settings.desktopWidgets (cada um com id, type, fx, fy, cols, rows, opts): fx/fy = posicao de 0 a 1
// dentro da area livre da tela; cols/rows = tamanho em celulas da grade). Ao aplicar um preset, quem ja existe
// desliza/muda de forma ate o novo lugar (DesktopLayer anima x, y, largura e altura).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.config
import qs.services
import qs.wallpaper

Singleton {
    id: root

    property bool peek: false             // traz a camada para a frente das janelas (para conferir/capturar)
    property bool editing: false          // modo de edicao (arrastar, trocar tamanho, remover)
    property string dragging: ""          // id do widget sendo arrastado (para as guias)
    // grade fixa, como no desktop do macOS: celulas de ~128 px com 16 px entre elas, esticadas so o bastante para a grade
    // encher a area livre (margem igual nas quatro bordas). Cada widget guarda a celula como fracao (fx = coluna / colunas
    // livres; 0,5 exato = centro da area, para o relogio no meio) e o tamanho em colunas e linhas.
    readonly property real gap: 16
    readonly property int gridCols: Math.max(1, Math.round((area.width + gap) / (128 + gap)))
    readonly property int gridRows: Math.max(1, Math.round((area.height + gap) / (128 + gap)))
    readonly property real cellW: (area.width + gap) / gridCols - gap
    readonly property real cellH: (area.height + gap) / gridRows - gap
    function pxW(n) { return Math.round(n * cellW + (n - 1) * gap) }
    function pxH(n) { return Math.round(n * cellH + (n - 1) * gap) }
    // a grade numa area qualquer (a da tela de bloqueio e outra): quantas celulas cabem e o canto, centrada na area
    function gridIn(a) {
        const sx = cellW + gap, sy = cellH + gap
        const c = Math.max(1, Math.floor((a.width + gap + 1) / sx)), r = Math.max(1, Math.floor((a.height + gap + 1) / sy))
        return { cols: c, rows: r, sx: sx, sy: sy, x: a.x + (a.width - (c * sx - gap)) / 2, y: a.y + (a.height - (r * sy - gap)) / 2 }
    }
    // celulas que um tamanho em pixels ocupa (tamanhos livres, como a foto, arredondam para cima)
    function spanOf(px, horiz) { return Math.max(1, Math.ceil((px + gap - 1) / ((horiz ? cellW : cellH) + gap))) }
    function sizeOf(w) { const f = w.type === "image" && opt(w, "kind") === "photo" ? opt(w, "size") : 0; return Qt.size(f > 0 ? f : pxW(w.cols), f > 0 ? f : pxH(w.rows)) }
    // canto em pixels de um widget pw x ph na fracao (fx, fy): a celula mais perto; 0,5 = centro exato da area
    function placeIn(a, fx, fy, pw, ph) {
        const g = gridIn(a)
        const x = Math.abs(fx - 0.5) < 1e-4 ? a.x + (a.width - pw) / 2 : g.x + Math.round(Math.max(0, Math.min(1, fx)) * Math.max(0, g.cols - spanOf(pw, true))) * g.sx
        const y = Math.abs(fy - 0.5) < 1e-4 ? a.y + (a.height - ph) / 2 : g.y + Math.round(Math.max(0, Math.min(1, fy)) * Math.max(0, g.rows - spanOf(ph, false))) * g.sy
        return Qt.point(Math.round(x), Math.round(y))
    }
    // fracao da celula mais perto do canto (x, y); com o meio do widget perto do meio da area, gruda no centro
    function snapIn(a, x, y, pw, ph) {
        const g = gridIn(a), fc = Math.max(0, g.cols - spanOf(pw, true)), fr = Math.max(0, g.rows - spanOf(ph, false))
        const cx = Math.abs(x + pw / 2 - (a.x + a.width / 2)) < 24, cy = Math.abs(y + ph / 2 - (a.y + a.height / 2)) < 24
        const i = Math.max(0, Math.min(fc, Math.round((x - g.x) / g.sx))), j = Math.max(0, Math.min(fr, Math.round((y - g.y) / g.sy)))
        return { fx: cx ? 0.5 : fc > 0 ? i / fc : 0, fy: cy ? 0.5 : fr > 0 ? j / fr : 0, cx: cx, cy: cy }
    }
    function hits(x, y, pw, ph, rects) {
        const right = x + pw - 1, bottom = y + ph - 1
        for (const r of rects) if (x < r.right && r.x < right && y < r.bottom && r.y < bottom) return true
        return false
    }
    // lugar livre: a fracao pedida se couber, senao a celula livre mais perto dela (nunca sobrepoe; tela cheia fica onde pediu)
    function freeNear(fx, fy, pw, ph, ids) {
        const a = area, rs = occupied.filter(r => !ids.includes(r.id)), p = placeIn(a, fx, fy, pw, ph)
        if (!hits(p.x, p.y, pw, ph, rs)) return { fx: fx, fy: fy }
        const g = gridIn(a), fc = Math.max(0, g.cols - spanOf(pw, true)), fr = Math.max(0, g.rows - spanOf(ph, false))
        let best = null, bd = 1e12
        for (let j = 0; j <= fr; j++) for (let i = 0; i <= fc; i++) {
            const x = g.x + i * g.sx, y = g.y + j * g.sy
            const d = (x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)
            if (d >= bd || hits(x, y, pw, ph, rs)) continue
            bd = d
            best = { fx: fc > 0 ? i / fc : 0, fy: fr > 0 ? j / fr : 0 }
        }
        return best ?? { fx: fx, fy: fy }
    }
    // destino do arrasto (a celula onde o widget vai cair), desenhado por baixo dos widgets
    property rect ghost: Qt.rect(0, 0, 0, 0)

    // ---------------- catalogo ----------------
    // cada widget: tamanhos (cols x rows, o primeiro e o padrao), grupo, opcoes proprias (esquema que o OptionsForm desenha)
    // tipos de opcao: seg (options [[valor, rotulo]]), switch, slider (from, to, step, suffix), text (multiline), font, color
    // ("" = automatico), image (caminho), list (uma linha por item). "when": { chave: valor | [valores] } mostra so nesse caso.
    readonly property var groups: [
        { id: "time", label: "Tempo" }, { id: "media", label: "Mídia" }, { id: "system", label: "Sistema" },
        { id: "work", label: "Produtividade" }, { id: "deco", label: "Decoração" }
    ]
    // secoes do formulario: "sec" agrupa as opcoes seguidas com o mesmo nome (o icone vem de secIcons); "icon" e "desc" por
    // opcao; nas opcoes seg o terceiro item e o icone; "preview": true desenha cada escolha com o proprio widget em miniatura
    readonly property var secIcons: ({ "Estilo": "palette", "Hora e data": "clock", "Números": "font", "Flor": "flowerOutline", "Ponteiros": "clockOutline",
        "Diário": "calendar", "Pixel": "grid", "Frase": "quoteClose", "Tela de bloqueio": "lockClock", "Mostrar": "eye", "Cidades": "earth",
        "Mês": "calendarWeek", "Capa": "album", "Conteúdo": "listChecks", "Som": "sineWave", "Medidas": "gauge", "Perfil": "accountCircle",
        "Lista": "checkbox", "Bloco": "noteText", "Tempos": "timer", "Texto": "text", "Fonte": "font", "Imagem": "image", "Conversão": "fileSwap",
        "Visual": "paint", "Composição": "view_grid", "Banner": "image", "Posição": "cursorMove", "Forma": "shape", "Enquadramento": "crop", "Adesivo": "sticker" })
    readonly property var catalog: [
        { type: "clock", group: "time", name: "Relógio", icon: "clock", desc: "Digital, flor com ponteiros, diário ou pixel; com frase opcional.",
          sizes: [[2, 1], [1, 1], [2, 2], [3, 1], [3, 2]], options: [
            { sec: "Estilo", key: "style", label: "Estilo", type: "seg", preview: true, def: "auto", options: [["auto", "Automático", "auto"], ["digital", "Digital", "clockDigital"], ["analog", "Flor", "flowerOutline"], ["daily", "Diário", "calendar"], ["pixel", "Pixel", "grid"]] },
            { sec: "Hora e data", key: "seconds", label: "Segundos", icon: "timer", type: "switch", def: true, when: { style: ["auto", "digital", "analog"] } },
            { sec: "Hora e data", key: "date", label: "Mostrar a data", icon: "calendar", type: "switch", def: true, when: { style: ["auto", "digital", "daily"] } },
            { sec: "Hora e data", key: "h12", label: "12 horas (AM/PM)", icon: "clockOutline", type: "switch", def: false },
            { sec: "Números", key: "vertical", label: "Hora em pé (horas sobre minutos)", icon: "alignVCenter", type: "switch", def: false, when: { style: ["auto", "digital"] } },
            { sec: "Números", key: "animate", label: "Números rolando ao trocar", icon: "animation", type: "switch", def: true, when: { style: ["auto", "digital", "pixel"] } },
            { sec: "Números", key: "align", label: "Alinhamento", type: "seg", def: "center", options: [["auto", "Pelo lugar", "magic"], ["left", "Esquerda", "alignLeft"], ["center", "Centro", "alignCenter"], ["right", "Direita", "alignRight"]], when: { style: ["auto", "digital", "daily"] } },
            { sec: "Flor", key: "sides", label: "Pétalas (0 = círculo)", icon: "flowerOutline", type: "slider", from: 0, to: 24, step: 1, def: 12, when: { style: "analog" } },
            { sec: "Flor", key: "dial", label: "Mostrador", type: "seg", preview: true, def: "dots", options: [["none", "Nada"], ["dots", "Pontos"], ["lines", "Traços"], ["numbers", "Números"], ["full", "Completo"]], when: { style: "analog" } },
            { sec: "Flor", key: "centerTime", label: "Horas no meio", icon: "numeric", desc: "Os números da hora no centro da flor, rolando ao trocar.", type: "switch", def: false, when: { style: "analog" } },
            { sec: "Flor", key: "hourMarks", label: "Disco com marcas das horas", icon: "dotsCircle", desc: "Um disco no meio com as 12 marcas.", type: "switch", def: false, when: { style: "analog" } },
            { sec: "Flor", key: "dateStyle", label: "Data no mostrador", type: "seg", preview: true, def: "bubble", options: [["bubble", "Bolha"], ["border", "Borda"], ["rect", "Etiqueta"], ["hide", "Sem"]], when: { style: "analog" } },
            { sec: "Flor", key: "bodyFill", label: "Corpo da flor", type: "seg", def: "solid", options: [["solid", "Cheio", "circleOutline"], ["glass", "Vidro", "glass"], ["none", "Só o contorno", "circleOutline"]], when: { style: "analog" } },
            { sec: "Flor", key: "markNow", label: "Destacar a hora de agora no mostrador", icon: "clockOutline", type: "switch", def: false, when: { style: "analog", dial: ["dots", "lines"] } },
            { sec: "Flor", key: "rotate", label: "Flor girando devagar", icon: "rotate", type: "switch", def: false, when: { style: "analog" } },
            { sec: "Ponteiros", key: "hourHand", label: "Horas", type: "seg", preview: true, def: "fill", options: [["classic", "Clássico"], ["fill", "Cheio"], ["hollow", "Vazado"], ["hide", "Sem"]], when: { style: "analog" } },
            { sec: "Ponteiros", key: "minuteHand", label: "Minutos", type: "seg", preview: true, def: "medium", options: [["classic", "Clássico"], ["thin", "Fino"], ["medium", "Médio"], ["bold", "Grosso"], ["hide", "Sem"]], when: { style: "analog" } },
            { sec: "Ponteiros", key: "secondHand", label: "Segundos", type: "seg", preview: true, def: "dot", options: [["dot", "Bolinha"], ["line", "Linha"], ["classic", "Clássico"], ["hide", "Sem"]], when: { style: "analog" } },
            { sec: "Diário", key: "variant", label: "Variante", type: "seg", preview: true, def: "badge", options: [["badge", "Selo"], ["morning", "Saudação"], ["script", "Manuscrito"], ["bold", "Forte"]], when: { style: "daily" } },
            { sec: "Pixel", key: "orientation", label: "Orientação", icon: "swap_vertical", type: "seg", def: "auto", options: [["auto", "Automática", "auto"], ["vertical", "Vertical", "swap_vertical"], ["horizontal", "Horizontal", "swap_horizontal"]], when: { style: "pixel" } },
            { sec: "Pixel", key: "pixelSize", label: "Tamanho do pixel", icon: "grid", type: "slider", from: 3, to: 14, step: 1, suffix: " px", def: 7, when: { style: "pixel" } },
            { sec: "Frase", key: "quote", label: "Frase embaixo", icon: "quoteClose", type: "text", def: "" },
            { sec: "Frase", key: "quoteLook", label: "Visual da frase", type: "seg", def: "pill", options: [["pill", "Pílula", "quoteClose"], ["plain", "Texto solto", "text"]] },
            { sec: "Frase", key: "quoteFont", label: "Frase na fonte do relógio", icon: "font", type: "switch", def: true },
            { sec: "Tela de bloqueio", key: "lockStyle", label: "Estilo na tela de bloqueio", type: "seg", preview: true, previewAs: "style", def: "same", options: [["same", "O mesmo", "check"], ["digital", "Digital", "clockDigital"], ["analog", "Flor", "flowerOutline"], ["daily", "Diário", "calendar"], ["pixel", "Pixel", "grid"]], when: { lock: true } }
          ] },
        { type: "weather", group: "time", name: "Clima", icon: "sun", desc: "Agora e a previsão (Open-Meteo, sem chave).", sizes: [[2, 1], [1, 1], [3, 1], [2, 2], [3, 2], [1, 2], [1, 3]], options: [
            { sec: "Mostrar", key: "show", label: "Conteúdo", type: "seg", preview: true, def: "auto", options: [["auto", "Conforme o tamanho", "auto"], ["now", "Só agora", "cloudSun"], ["hours", "Próximas horas", "clockOutline"], ["days", "Próximos dias", "calendarWeek"]] }
          ] },
        { type: "world", group: "time", name: "Relógio mundial", icon: "web", desc: "Várias cidades ao mesmo tempo.", sizes: [[2, 1], [2, 2], [3, 1], [1, 2]], options: [
            { sec: "Cidades", key: "zones", label: "Fusos (um por linha: Região/Cidade; ou use a engrenagem do widget)", type: "list", def: ["America/Sao_Paulo", "Europe/London", "Asia/Tokyo", "America/New_York"] },
            { sec: "Visual", key: "faces", label: "Mostrar como", type: "seg", preview: true, def: "digital", options: [["digital", "Digital", "clockDigital"], ["analog", "Ponteiros", "clockOutline"]] },
            { sec: "Visual", key: "hours", label: "Horas", type: "seg", def: "auto", options: [["auto", "Do shell", "auto"], ["24", "24 h", "clockOutline"], ["12", "12 h (AM/PM)", "clockOutline"]] },
            { sec: "Visual", key: "dayRole", label: "Cor do dia", type: "role", def: "auto", roles: ["auto", "primary", "secondary", "tertiary", "primaryContainer", "secondaryContainer", "tertiaryContainer"] },
            { sec: "Visual", key: "nightRole", label: "Cor da noite", type: "role", def: "auto", roles: ["auto", "primaryContainer", "secondaryContainer", "tertiaryContainer", "surfaceVariant", "surfaceHigh", "bg", "track"] },
            { sec: "Visual", key: "showOffset", label: "Mostrar a diferença de fuso (UTC)", icon: "earth", type: "switch", def: true, when: { faces: "digital" } },
            { sec: "Visual", key: "showSun", label: "Sol e lua no cartão", icon: "wSun", type: "switch", def: true, when: { faces: "digital" } },
            { sec: "Visual", key: "copyOnClick", label: "Clicar numa cidade copia a hora", icon: "copy", type: "switch", def: false },
            { sec: "Visual", key: "vertical", label: "Empilhar na vertical", icon: "alignVCenter", type: "switch", def: false }
          ] },
        { type: "calendar", group: "time", name: "Calendário", icon: "calendar", desc: "O mês, a semana ou o dia de hoje.", sizes: [[2, 2], [1, 1], [2, 1], [3, 2]], options: [
            { sec: "Mês", key: "weekStart", label: "Semana começa no", type: "seg", def: 0, options: [[0, "Domingo"], [1, "Segunda"]] },
            { sec: "Mês", key: "weekends", label: "Destacar fins de semana", icon: "calendarWeek", type: "switch", def: true },
            { sec: "Mês", key: "weekNumbers", label: "Número da semana", icon: "numeric", type: "switch", def: false }
          ] },
        { type: "media", group: "media", name: "Mídia", icon: "music", desc: "Capa, música, controles e letra sincronizada.", sizes: [[2, 1], [3, 1], [2, 2], [1, 1], [3, 2], [2, 3]], options: [
            { sec: "Conteúdo", key: "onlyActive", label: "Só o player ativo", icon: "play", desc: "Ignora players pausados: sem nada tocando mostra 'Nada tocando'.", type: "switch", def: false },
            { sec: "Conteúdo", key: "controls", label: "Controles", icon: "play", type: "switch", def: true },
            { sec: "Conteúdo", key: "titles", label: "Título e artista", icon: "text", type: "switch", def: true },
            { sec: "Conteúdo", key: "lyrics", label: "Letra sincronizada", icon: "quoteClose", desc: "Busca no lrclib.net pelo nome da música.", type: "switch", def: false },
          ] },
        { type: "visualizer", group: "media", name: "Visualizador", icon: "pulse", desc: "As frequências do som tocando (precisa do cava).", sizes: [[3, 1], [2, 1], [4, 1], [2, 2]], options: [
            { sec: "Estilo", key: "vstyle", label: "Estilo", type: "seg", def: "bars", options: [["bars", "Barras", "equalizer"], ["mirror", "Espelho", "swap_vertical"], ["wave", "Onda", "sineWave"], ["dots", "Pontos", "dotsCircle"], ["ring", "Anel", "circleOutline"], ["aurora", "Aurora", "wave2"]] },
            { sec: "Estilo", key: "colors", label: "Cores", type: "seg", def: "theme", options: [["theme", "Tema", "palette"], ["cover", "Capa da música", "album"], ["mono", "Uma cor", "swatch"]] },
            { sec: "Som", key: "bars", label: "Faixas", icon: "equalizer", type: "slider", from: 8, to: 64, step: 4, def: 32 },
            { sec: "Som", key: "sensitivity", label: "Sensibilidade", icon: "gauge", type: "slider", from: 30, to: 300, step: 10, suffix: " %", def: 100 },
            { sec: "Som", key: "idleHide", label: "Esconder quando nada toca", icon: "eyeOff", type: "switch", def: true },
            { sec: "Detalhes", key: "peaks", label: "Pontas que caem devagar", icon: "equalizer", type: "switch", def: false, when: { vstyle: "bars" } },
            { sec: "Detalhes", key: "gradient", label: "Degradê das barras", type: "seg", def: "vertical", options: [["vertical", "De baixo para cima", "alignVCenter"], ["intensity", "Pela intensidade", "pulse"], ["flat", "Cor única", "circleOutline"]], when: { vstyle: ["bars", "mirror", "dots"] } },
            { sec: "Detalhes", key: "capShape", label: "Pontas das barras", type: "seg", def: "round", options: [["round", "Redondas", "circleOutline"], ["square", "Retas", "image"]], when: { vstyle: ["bars", "mirror"] } },
            { sec: "Detalhes", key: "floor", label: "Reflexo no chão", icon: "wave2", type: "switch", def: false, when: { vstyle: "bars" } },
            { sec: "Detalhes", key: "pulse", label: "Pulsar no grave", icon: "pulse", type: "switch", def: false, when: { vstyle: ["bars", "mirror", "ring"] } },
            { sec: "Detalhes", key: "cover", label: "Capa no meio do anel", icon: "album", type: "switch", def: true, when: { vstyle: "ring" } },
            { sec: "Detalhes", key: "bandH", label: "Altura das faixas", icon: "alignVCenter", type: "slider", from: 30, to: 100, step: 5, suffix: " %", def: 100, when: { vstyle: ["bars", "mirror", "wave", "dots", "aurora"] } },
            { sec: "Detalhes", key: "dock", label: "Fixo embaixo, largura toda", icon: "alignVCenter", desc: "Cola o visualizador na base da tela, de ponta a ponta.", type: "switch", def: false },
            { sec: "Detalhes", key: "ringSize", label: "Tamanho do anel", icon: "circleOutline", type: "slider", from: 40, to: 130, step: 5, suffix: " %", def: 100, when: { vstyle: "ring" } }
          ] },
        { type: "system", group: "system", name: "Sistema", icon: "chip", desc: "CPU, memória, disco, temperatura, GPU e rede.", sizes: [[2, 1], [1, 1], [2, 2], [3, 1], [1, 2], [1, 3]], options: [
            { sec: "Medidas", key: "metrics", label: "O que mostrar", type: "seg", def: "basic", options: [["basic", "CPU, RAM, disco", "chip"], ["hot", "CPU, temperatura, GPU", "thermo"], ["all", "Tudo", "dashboard"]] },
            { sec: "Visual", key: "vertical", label: "Empilhar na vertical", icon: "alignVCenter", type: "switch", def: false },
            { sec: "Visual", key: "warn", label: "Avisar em vermelho (acima de 85 %, ou bateria abaixo de 15 %)", icon: "bell", type: "switch", def: true },
            { sec: "Visual", key: "clickOpen", label: "Clicar abre o monitor de tarefas", icon: "chart", type: "switch", def: false }
          ] },
        { type: "user", group: "system", name: "Usuário", icon: "account", desc: "Sua foto, saudação e o computador.", sizes: [[2, 1], [3, 1], [1, 1], [2, 2], [1, 2], [2, 3]], options: [
            { sec: "Estilo", key: "look", label: "Composição", type: "seg", preview: true, def: "auto", options: [["auto", "Sereno", "auto"], ["classic", "Coluna", "view_column"], ["end4", "Como o end4", "view_grid"], ["box", "Caixa", "view_grid"], ["hero", "Capa", "image"], ["photo", "Só a foto", "account"], ["strip", "Faixa", "view_column"]] },
            { sec: "Banner", key: "banner", label: "Imagem da capa", type: "seg", def: "wallpaper", options: [["wallpaper", "Wallpaper atrás", "image"], ["profile", "Minha foto", "account"], ["path", "Outra imagem", "folderOpen"]], when: { look: ["end4", "hero"] } },
            { sec: "Banner", key: "bannerPath", label: "Imagem", type: "image", def: "", when: { look: ["end4", "hero"], banner: "path" } },
            { sec: "Perfil", key: "quipSource", label: "Frase", type: "seg", def: "weather", options: [["weather", "Do tempo", "cloudSun"], ["smart", "Esperta (avisos e tempo)", "bell"], ["custom", "Minha frase", "pencil"], ["none", "Nenhuma", "close"]], when: { look: ["end4", "box"] } },
            { sec: "Perfil", key: "quipText", label: "Minha frase", icon: "quoteClose", type: "text", def: "", when: { look: ["end4", "box"], quipSource: "custom" } },
            { sec: "Perfil", key: "buttonStyle", label: "Botões", type: "seg", def: "pill", options: [["pill", "Bloquear + círculos", "lock"], ["outline", "Três círculos", "circleOutline"], ["icon", "Só ícones", "dotsGrid"]], when: { look: ["end4", "box", "hero"] } },
            { sec: "Perfil", key: "greeting", label: "Saudação", icon: "greeting", type: "switch", def: true },
            { sec: "Perfil", key: "info", label: "Linha de informação", type: "seg", def: "uptime", options: [["uptime", "Tempo ligado", "timer"], ["host", "Usuário@máquina", "desktop"], ["kernel", "Sistema e kernel", "linux"], ["none", "Nada", "close"]] },
            { sec: "Perfil", key: "buttons", label: "Botões de atalho (bloquear, ajustes, energia)", icon: "lock", type: "switch", def: true },
            { sec: "Perfil", key: "avatarShape", label: "Forma da foto", type: "seg", preview: true, def: "circle", options: Shapes.list }
          ] },
        { type: "todo", group: "work", name: "Tarefas", icon: "check", desc: "Lista de afazeres que fica salva.", sizes: [[2, 2], [2, 1], [3, 2], [2, 3]], options: [
            { sec: "Estilo", key: "look", label: "Composição", type: "seg", preview: true, def: "auto", options: [["auto", "Sereno", "auto"], ["end4", "Como o end4", "view_grid"], ["lines", "Linhas", "view_column"]] },
            { sec: "Estilo", key: "rowPalette", label: "Cores das linhas", type: "seg", def: "cycle", options: [["cycle", "Alternadas", "palette"], ["primary", "Primária", "circleOutline"], ["tertiary", "Terciária", "circleOutline"], ["none", "Sem cor", "close"]], when: { look: "end4" } },
            { sec: "Estilo", key: "header", label: "Cabeçalho", type: "seg", def: "title", options: [["title", "Título e +", "plus"], ["field", "Campo no topo", "pencil"], ["none", "Sem", "close"]], when: { look: "end4" } },
            { sec: "Estilo", key: "checkShape", label: "Marca de concluída", type: "seg", def: "circle", options: [["circle", "Círculo", "circleOutline"], ["square", "Quadrado", "checkbox"]], when: { look: "end4" } },
            { sec: "Lista", key: "doneStyle", label: "Concluídas", type: "seg", def: "strike", options: [["strike", "Riscadas", "minus"], ["fade", "Apagadas", "blur"], ["hide", "Escondidas", "eyeOff"]] },
            { sec: "Lista", key: "progress", label: "Barra de progresso", icon: "progressCheck", type: "switch", def: true }
          ] },
        { type: "notes", group: "work", name: "Notas", icon: "pencil", desc: "Um bloco de notas que fica salvo.", sizes: [[2, 2], [2, 1], [3, 2], [1, 1]], options: [
            { sec: "Estilo", key: "look", label: "Composição", type: "seg", preview: true, def: "auto", options: [["auto", "Sereno", "auto"], ["end4", "Como o end4", "view_grid"], ["lines", "Linhas", "view_column"]] },
            { sec: "Estilo", key: "rowPalette", label: "Cores das linhas", type: "seg", def: "cycle", options: [["cycle", "Alternadas", "palette"], ["primary", "Primária", "circleOutline"], ["tertiary", "Terciária", "circleOutline"], ["none", "Sem cor", "close"]], when: { look: "end4" } },
            { sec: "Bloco", key: "title", label: "Título", icon: "tag", type: "text", def: "Notas" },
            { sec: "Bloco", key: "mono", label: "Fonte de código", icon: "keyboard", type: "switch", def: false },
            { sec: "Bloco", key: "size", label: "Tamanho da letra", icon: "textSize", type: "slider", from: 10, to: 28, step: 1, suffix: " px", def: 14 }
          ] },
        { type: "timer", group: "work", name: "Timers", icon: "timer", desc: "Cronômetro, contagem regressiva e pomodoro.", sizes: [[2, 1], [2, 2], [1, 1], [3, 1], [4, 1], [1, 3]], options: [
            { sec: "Estilo", key: "look", label: "Composição", type: "seg", preview: true, def: "auto", options: [["auto", "Sereno", "auto"], ["classic", "Anel", "circleOutline"], ["end4", "Como o end4", "view_grid"], ["cards", "Cartões no tom", "dashboard"], ["compact", "Compacto", "timer"]] },
            { sec: "Estilo", key: "chips", label: "Botões +1m e +5m", icon: "plus", type: "switch", def: true, when: { look: ["end4", "cards"], mode: ["countdown", "all"] } },
            { sec: "Tempos", key: "mode", label: "Modo", type: "seg", def: "pomodoro", options: [["all", "Os três", "dashboard"], ["pomodoro", "Pomodoro", "target"], ["countdown", "Regressivo", "timer"], ["stopwatch", "Cronômetro", "stopwatch"]] },
            { sec: "Tempos", key: "flip", label: "Tiles na vertical", icon: "dashboard", type: "switch", def: false, when: { mode: "all" } },
            { sec: "Tempos", key: "focus", label: "Foco", icon: "target", type: "slider", from: 5, to: 90, step: 5, suffix: " min", def: 25, when: { mode: ["pomodoro", "all"] } },
            { sec: "Tempos", key: "pause", label: "Pausa", icon: "coffee", type: "slider", from: 1, to: 30, step: 1, suffix: " min", def: 5, when: { mode: ["pomodoro", "all"] } },
            { sec: "Tempos", key: "longPause", label: "Pausa longa", icon: "sleep", type: "slider", from: 5, to: 60, step: 5, suffix: " min", def: 15, when: { mode: ["pomodoro", "all"] } },
            { sec: "Tempos", key: "cycles", label: "Ciclos até a pausa longa", icon: "repeat", type: "slider", from: 2, to: 8, step: 1, def: 4, when: { mode: ["pomodoro", "all"] } },
            { sec: "Tempos", key: "minutes", label: "Duração", icon: "timer", type: "slider", from: 1, to: 180, step: 1, suffix: " min", def: 10, when: { mode: ["countdown", "all"] } },
            { sec: "Tempos", key: "notify", label: "Avisar ao terminar", icon: "bellRing", type: "switch", def: true },
            { sec: "Tempos", key: "sound", label: "Tocar um som ao terminar", icon: "volume", type: "switch", def: true, when: { notify: true } }
          ] },
        { type: "text", group: "deco", name: "Texto", icon: "compose", desc: "Uma frase, com a fonte e a cor que quiser.", sizes: [[3, 1], [2, 1], [4, 1], [2, 2], [4, 2]], options: [
            { sec: "Texto", key: "text", label: "Texto", desc: "Variáveis: {time} hora, {date} data, {battery} bateria.", type: "text", multiline: true, def: "Olá, mundo" },
            { sec: "Estilo", key: "fill", label: "Preenchimento", type: "seg", def: "solid", options: [["solid", "Cor do tom", "circleOutline"], ["accent", "Destaque", "palette"], ["gradient", "Degradê", "blur"]] },
            { sec: "Estilo", key: "outline", label: "Contorno", icon: "circleOutline", type: "switch", def: false },
            { sec: "Estilo", key: "outlineRole", label: "Cor do contorno", type: "role", def: "bg", roles: ["bg", "text", "primary", "secondary", "tertiary"], when: { outline: true } },
            { sec: "Estilo", key: "backing", label: "Base atrás do texto", type: "seg", def: "none", options: [["none", "Sem", "close"], ["pill", "Pílula", "circleOutline"], ["panel", "Caixa", "view_grid"]] },
            { sec: "Estilo", key: "blend", label: "Opacidade do texto", icon: "blur", type: "slider", from: 20, to: 100, step: 5, suffix: " %", def: 100 },
            { sec: "Fonte", key: "font", label: "Fonte", type: "font", def: "" },
            { sec: "Fonte", key: "size", label: "Tamanho", icon: "textSize", type: "slider", from: 12, to: 200, step: 2, suffix: " px", def: 64 },
            { sec: "Fonte", key: "weight", label: "Peso", icon: "bold", type: "slider", from: 100, to: 900, step: 100, def: 600 },
            { sec: "Fonte", key: "italic", label: "Itálico", icon: "italic", type: "switch", def: false },
            { sec: "Fonte", key: "align", label: "Alinhamento", type: "seg", def: "center", options: [["left", "Esquerda", "alignLeft"], ["center", "Centro", "alignCenter"], ["right", "Direita", "alignRight"]] },
            { sec: "Fonte", key: "shadow", label: "Sombra", icon: "textShadow", type: "switch", def: true }
          ] },
        { type: "image", group: "deco", name: "Imagem", icon: "image", desc: "Foto numa forma, cartão com legenda ou adesivo. Solte uma imagem nele para trocar.", sizes: [[2, 2], [1, 1], [2, 1], [3, 2], [2, 3]], free: true, options: [
            { sec: "Imagem", key: "path", label: "Imagem", type: "image", def: "" },
            { sec: "Estilo", key: "look", label: "Composição", type: "seg", preview: true, def: "auto", when: { kind: "card" }, options: [["auto", "Atual", "auto"], ["end4", "Como o end4", "view_grid"], ["polaroid", "Polaroid", "imageFrame"], ["film", "Filme", "image"]] },
            { sec: "Imagem", key: "overlay", label: "Legenda sobre a foto", icon: "tag", type: "switch", def: false, when: { kind: "card", look: "end4" } },
            { sec: "Imagem", key: "captionPos", label: "Posição da legenda", type: "seg", def: "bottom", options: [["bottom", "Embaixo", "alignVCenter"], ["top", "Em cima", "alignVCenter"]], when: { kind: "card", look: "end4", overlay: true } },
            { sec: "Imagem", key: "kind", label: "Tipo", type: "seg", preview: true, def: "photo", options: [["photo", "Foto", "image"], ["card", "Cartão", "imageFrame"], ["sticker", "Adesivo", "sticker"]] },
            { sec: "Forma", key: "shape", label: "Forma", type: "seg", preview: true, def: "rounded", options: Shapes.list, when: { kind: "photo" } },
            { sec: "Forma", key: "sides", label: "Pétalas", icon: "flowerOutline", type: "slider", from: 3, to: 24, step: 1, def: 10, when: { kind: "photo", shape: "flower" } },
            { sec: "Enquadramento", key: "fit", label: "Encaixe", type: "seg", def: "crop", options: [["crop", "Preencher a forma", "crop"], ["fit", "Imagem inteira", "fullscreen"]], when: { kind: ["photo", "card"] } },
            { sec: "Enquadramento", key: "zoom", label: "Zoom", icon: "arrow_expand", desc: "Editando, a roda do mouse em cima da foto também dá zoom.", type: "slider", from: 100, to: 400, step: 5, suffix: " %", def: 100, when: { kind: ["photo", "card"], fit: "crop" } },
            { sec: "Enquadramento", key: "panX", label: "Posição na horizontal", icon: "swap_horizontal", desc: "Qual parte aparece: -100 % mostra a esquerda, 100 % a direita.", type: "slider", from: -100, to: 100, step: 5, suffix: " %", def: 0, when: { kind: ["photo", "card"], fit: "crop" } },
            { sec: "Enquadramento", key: "panY", label: "Posição na vertical", icon: "swap_vertical", type: "slider", from: -100, to: 100, step: 5, suffix: " %", def: 0, when: { kind: ["photo", "card"], fit: "crop" } },
            { sec: "Enquadramento", key: "tilt", label: "Inclinação", icon: "rotate", desc: "Editando, a alça redonda em cima do widget gira arrastando.", type: "slider", from: -180, to: 180, step: 1, suffix: "°", def: 0, when: { kind: ["photo", "sticker"] } },
            { sec: "Forma", key: "size", label: "Tamanho livre", icon: "arrow_expand", desc: "0 usa o tamanho da grade; senão a foto fica quadrada com esse lado.", type: "slider", from: 0, to: 600, step: 10, suffix: " px", def: 0, when: { kind: "photo" } },
            { sec: "Imagem", key: "caption", label: "Legenda", desc: "Na composição como o end4, ligue também \"Legenda sobre a foto\".", icon: "tag", type: "text", def: "", when: { kind: "card", look: ["auto", "end4", "polaroid"] } },
            { sec: "Adesivo", key: "outline", label: "Contorno branco", icon: "circleOutline", type: "slider", from: 0, to: 16, step: 1, suffix: " px", def: 8, when: { kind: "sticker" } },
            { sec: "Adesivo", key: "outlineColor", label: "Cor do contorno", type: "color", def: "#ffffff", when: { kind: "sticker" } }
          ] },
        { type: "convert", group: "deco", name: "Conversor de imagens", icon: "fileSwap", desc: "Solte imagens nele e elas viram PNG, JPG, WEBP, AVIF, BMP, TIFF ou PDF.", sizes: [[2, 2], [2, 1], [1, 1], [3, 2]], options: [
            { sec: "Conversão", key: "format", label: "Converter para", type: "seg", def: "webp", options: [["png", "PNG"], ["jpg", "JPG"], ["webp", "WEBP"], ["avif", "AVIF"], ["bmp", "BMP"], ["tiff", "TIFF"], ["pdf", "PDF"]] },
            { sec: "Conversão", key: "quality", label: "Qualidade", icon: "tuneVariant", type: "slider", from: 30, to: 100, step: 5, suffix: " %", def: 85, when: { format: ["jpg", "webp", "avif"] } },
            { sec: "Conversão", key: "where", label: "Salvar em", type: "seg", def: "same", options: [["same", "Mesma pasta", "folder"], ["downloads", "Downloads", "download"]] },
            { sec: "Conversão", key: "keep", label: "Manter o original", icon: "copy", type: "switch", def: true },
            { sec: "Conversão", key: "merge", label: "Juntar tudo em um PDF", icon: "fileSwap", desc: "Várias imagens soltas de uma vez viram um único PDF.", type: "switch", def: false, when: { format: "pdf" } }
          ] }
    ]
    // opcoes que todo widget tem
    readonly property var commonOptions: [
        { sec: "Posição", key: "place", label: "Posição", type: "seg", def: "free", options: [["free", "Onde eu deixar", "cursorMove"], ["calm", "Área calma", "leaf"], ["busy", "Área movimentada", "sparkle"]] },
        { sec: "Tela de bloqueio", key: "lock", label: "Mostrar também na tela de bloqueio", icon: "lock", type: "switch", def: false },
        { sec: "Tela de bloqueio", key: "lockOnly", label: "Só na tela de bloqueio", icon: "lockClock", desc: "Some da área de trabalho (aparece apagado enquanto você edita).", type: "switch", def: false, when: { lock: true } }
    ]
    // fundo padrao de cada tipo (relogio e texto ficam bem soltos no wallpaper)
    readonly property var cardDefaults: ({ clock: "none", text: "none", visualizer: "none", image: "none" })
    function info(type) { return catalog.find(c => c.type === type) ?? catalog[0] }
    function optionsOf(type) {
        // as opcoes de "Tela de bloqueio" do proprio widget (ex.: estilo do relogio) vao junto com as comuns da mesma secao
        const own = info(type).options, lockOwn = own.filter(o => o.sec === "Tela de bloqueio")
        return own.filter(o => o.sec !== "Tela de bloqueio").concat(commonOptions, lockOwn)
    }
    // padroes de cada tipo { tipo: { chave: def } }, montado uma vez: opt() e chamada por quase todo binding dos widgets
    // e antes remontava a lista inteira de opcoes a cada chamada (228 mil chamadas numa troca de wallpaper)
    readonly property var defs: {
        const out = {}
        for (const c of catalog) {
            const m = {}
            for (const o of optionsOf(c.type)) if (m[o.key] === undefined) m[o.key] = o.def
            out[c.type] = m
        }
        return out
    }
    // valor de uma opcao com o padrao do esquema
    function opt(w, key) {
        const o = (w && w.opts) || {}
        if (Settings.deskDropped.indexOf(key) >= 0) return undefined   // opcoes cortadas: o que sobrou salvo nao vale mais
        if (w?.type === "todo" && key === "doneStyle" && o.hideDone === true) return "hide"
        if (o[key] !== undefined) return o[key]
        const d = defs[w ? w.type : ""] ?? defs[catalog[0].type]
        return d[key]
    }
    function shown(w, def) {
        if (!def.when) return true
        // o Repeater entrega as listas do esquema como listas do Qt (Array.isArray da falso): Array.from resolve as duas
        for (const k in def.when) { const v = opt(w, k), want = def.when[k]; if (want !== null && typeof want === "object" ? Array.from(want).indexOf(v) < 0 : v !== want) return false }
        return true
    }

    // sombra dos widgets (pagina Aparencia > Sombras e brilhos): "light" = wallpaper claro embaixo (no automatico vira brilho)
    function shadowGlow(light) { const m = Settings.desktopShadowMode; return m === "light" || m === "accent" || (m === "auto" && light) }
    function shadowColor(light) {
        const k = Settings.desktopShadowStrength / 100, m = Settings.desktopShadowMode
        if (m === "accent") return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Math.min(1, k * 0.9))
        return shadowGlow(light) ? Qt.rgba(1, 1, 1, k * 0.4) : Qt.rgba(0, 0, 0, k)
    }
    function shadowBlur(light) { return Settings.desktopShadowSize / 100 * (shadowGlow(light) ? 0.6 : 1) }
    function shadowOffset(light) { return shadowGlow(light) ? 0 : Settings.desktopShadowOffset }

    // widgets com campo de texto pedem o teclado (a camada da area de trabalho normalmente nao recebe teclas)
    property var keyWant: ({})
    readonly property bool typing: Object.keys(keyWant).some(k => keyWant[k])
    // com o mouse em cima de um campo em uso: foco exclusivo (o Hyprland nao entrega o teclado a camada de baixo so pelo clique)
    readonly property bool typingHere: Object.keys(keyWant).some(k => keyWant[k] && k.indexOf("-h-") > 0 && keyWant[k.replace("-h-", "-f-")])
    function wantKeys(key, on) { if (!!keyWant[key] === on) return; const m = Object.assign({}, keyWant); m[key] = on; keyWant = m }

    function find(id) { return (Settings.desktopWidgets || []).find(w => w.id === id) ?? null }
    function mutate(fn, key, quiet) {
        if (!quiet) snap(key)
        const list = JSON.parse(JSON.stringify(Settings.desktopWidgets || []))
        fn(list)
        Settings.desktopWidgets = list
    }
    // timers que sairam do layout (apagados, visual trocado, desfeito) param de contar: o estado deles em Timers some junto
    property var timerIds: ({})
    function syncTimers() {
        const now = {}
        for (const w of Settings.desktopWidgets || []) if (w.type === "timer") now[w.id] = true
        for (const id in timerIds) if (!now[id]) Timers.forget(id)
        timerIds = now
    }
    Connections { target: Settings; function onDesktopWidgetsChanged() { root.syncTimers() } }
    Component.onCompleted: syncTimers()

    // ---------------- desfazer / refazer (so enquanto edita; ate 30 passos) ----------------
    // pilha de fotos de Settings.desktopWidgets; "key" junta mudancas seguidas da mesma opcao (arrastar um slider = 1 passo)
    property var undoS: []
    property var redoS: []
    readonly property int undoN: undoS.length
    readonly property int redoN: redoS.length
    property string snapKey: ""
    property double snapT: 0
    function snap(key) {
        const now = Date.now()
        if (key && key === snapKey && now - snapT < 900) { snapT = now; return }
        snapKey = key ?? ""; snapT = now
        const u = undoS.slice(-29); u.push(JSON.stringify(Settings.desktopWidgets || [])); undoS = u
        if (redoS.length) redoS = []
    }
    function restoreSnap(js) {
        Settings.desktopWidgets = JSON.parse(js)
        if (selected !== "" && !find(selected)) selected = ""
        selection = selection.filter(x => !!find(x))
        snapKey = ""
    }
    function undo() {
        if (!undoS.length) return
        const u = undoS.slice(), js = u.pop(), r = redoS.slice(-29)
        r.push(JSON.stringify(Settings.desktopWidgets || []))
        undoS = u; redoS = r; restoreSnap(js)
    }
    function redo() {
        if (!redoS.length) return
        const r = redoS.slice(), js = r.pop(), u = undoS.slice(-29)
        u.push(JSON.stringify(Settings.desktopWidgets || []))
        redoS = r; undoS = u; restoreSnap(js)
    }
    // empurrao com as setas: dc/dr em celulas, vale para a selecao (ou o widget aberto)
    function nudge(dc, dr) {
        const ids = selection.length ? selection : (selected !== "" ? [selected] : [])
        if (!ids.length || locked) return
        const ps = [], g = gridIn(area)
        for (const id of ids) {
            const w = find(id)
            if (!w) continue
            const s = sizeOf(w), p = posOf(w), q = placeIn(area, p.fx, p.fy, s.width, s.height)
            const t = snapIn(area, q.x + dc * g.sx, q.y + dr * g.sy, s.width, s.height)
            ps.push({ id: id, fx: dc !== 0 && t.cx && Math.abs(p.fx - 0.5) < 1e-4 ? snapIn(area, q.x + dc * g.sx * 1.5, q.y, s.width, s.height).fx : t.fx,
                      fy: dr !== 0 && t.cy && Math.abs(p.fy - 0.5) < 1e-4 ? snapIn(area, q.x, q.y + dr * g.sy * 1.5, s.width, s.height).fy : t.fy })
        }
        if (ps.length) setPosMany(ps, "nudge")
    }
    // galeria "Adicionar widget" (ponto do clique; -1 = meio da area)
    property bool galleryOpen: false
    property real galleryX: -1
    property real galleryY: -1
    function openGallery(px, py) { galleryX = px; galleryY = py; galleryOpen = true }
    function addAt(type, px, py) {
        const c = info(type), a = area
        const pw = pxW(c.sizes[0][0]), ph = pxH(c.sizes[0][1])
        const cx = px < 0 ? a.x + a.width / 2 : px, cy = py < 0 ? a.y + a.height / 2 : py
        Settings.desktopOn = true
        const t = snapIn(a, cx - pw / 2, cy - ph / 2, pw, ph)
        return add(type, freeNear(t.fx, t.fy, pw, ph, []))
    }
    // inspetor: aba aberta, painel recolhido pelo chip do widget, secoes abertas/fechadas (lembradas entre widgets)
    property string inspTab: "layout"
    property bool inspOpen: true
    property var secOpen: ({})
    function setSecOpen(k, on) { const m = Object.assign({}, secOpen); m[k] = on; secOpen = m }
    onSelectedChanged: inspOpen = true
    // secao -> aba do inspetor (Layout | Aparencia | Conteudo); o que nao esta aqui vai para Conteudo; "look" (composicao) sempre no Layout
    readonly property var secTab: ({ "Posição": "layout", "Tela de bloqueio": "layout",
        "Estilo": "look", "Visual": "look", "Composição": "look", "Números": "look", "Flor": "look", "Ponteiros": "look", "Pixel": "look",
        "Fonte": "look", "Forma": "look", "Enquadramento": "look", "Detalhes": "look" })
    function tabOf(d) { return d.key === "look" ? "layout" : (secTab[d.sec] ?? "content") }
    // copiar/colar estilo: so opcoes de aparencia (as comuns valem para qualquer tipo; as do tipo so no mesmo tipo)
    property var styleClip: null
    function styleKeys(type, same) {
        const out = []
        for (const d of optionsOf(type)) if (tabOf(d) === "look" && (same || commonOptions.some(c => c.key === d.key))) out.push(d.key)
        return out
    }
    function copyStyle(id) {
        const w = find(id)
        if (!w) return
        const o = {}
        for (const k of styleKeys(w.type, true)) if (w.opts && w.opts[k] !== undefined) o[k] = w.opts[k]
        styleClip = { type: w.type, o: o }
    }
    function pasteStyle(id) {
        const w = find(id), c = styleClip
        if (!w || !c) return
        const ks = styleKeys(w.type, w.type === c.type)
        mutate(l => { const x = l.find(z => z.id === id); if (!x) return; x.opts = x.opts || {}; for (const k of ks) if (c.o[k] !== undefined) x.opts[k] = c.o[k] })
    }
    // mesma composicao (look) em todos os widgets cujo tipo a tem
    function applyLookAll(id) {
        const w = find(id)
        if (!w) return
        const v = opt(w, "look")
        mutate(l => { for (const x of l) {
            const d = optionsOf(x.type).find(o => o.key === "look")
            if (d && Array.from(d.options).some(o => o[0] === v)) { x.opts = x.opts || {}; x.opts.look = v } } })
    }
    function resetOpt(id, k) { mutate(l => { const w = l.find(x => x.id === id); if (w && w.opts) delete w.opts[k] }) }
    function add(type, at) {
        const c = info(type)
        const id = type + "-" + Date.now().toString(36)
        const p = at ?? freeNear(0, 0, pxW(c.sizes[0][0]), pxH(c.sizes[0][1]), [])
        mutate(l => l.push({ id: id, type: type, fx: p.fx, fy: p.fy, cols: c.sizes[0][0], rows: c.sizes[0][1], opts: {} }))
        editing = true
        selected = id
        return id
    }
    function duplicate(id) {
        const w = find(id)
        if (!w) return
        const c = JSON.parse(JSON.stringify(w))
        c.id = w.type + "-" + Date.now().toString(36)
        const sz = sizeOf(w), p = posOf(w), q = placeIn(area, p.fx, p.fy, sz.width, sz.height)
        const t = snapIn(area, q.x + sz.width + gap, q.y, sz.width, sz.height), f = freeNear(t.fx, t.fy, sz.width, sz.height, [])
        c.fx = f.fx; c.fy = f.fy
        if (c.opts && c.opts.place) c.opts.place = "free"
        mutate(l => l.push(c))
        selected = c.id
    }
    function remove(id) { if (selected === id) selected = ""; selection = selection.filter(x => x !== id); mutate(l => { const i = l.findIndex(w => w.id === id); if (i >= 0) l.splice(i, 1) }) }
    function setPos(id, fx, fy) { mutate(l => { const w = l.find(x => x.id === id); if (w) { w.fx = fx; w.fy = fy; if (w.opts && w.opts.place && w.opts.place !== "free") w.opts.place = "free" } }) }
    function setOpt(id, k, v) { mutate(l => { const w = l.find(x => x.id === id); if (w) { w.opts = w.opts || {}; if (w.type === "todo" && k === "doneStyle") delete w.opts.hideDone; w.opts[k] = v } }, "o:" + id + ":" + k) }
    // tamanho e lugar de uma vez (alca do canto); tamanhos quebrados so nos widgets "free" (imagem)
    function setGeom(id, c, r, fx, fy) { mutate(l => { const w = l.find(x => x.id === id); if (w) { const f = !!info(w.type).free; w.cols = Math.max(f ? 0.5 : 1, Math.min(6, c)); w.rows = Math.max(f ? 0.5 : 1, Math.min(5, r)); w.fx = fx; w.fy = fy; if (w.opts && w.opts.place && w.opts.place !== "free") w.opts.place = "free" } }) }
    function setSize(id, c, r) {
        mutate(l => {
            const w = l.find(x => x.id === id)
            if (!w) return
            const p = posOf(w)
            w.cols = Math.max(1, Math.min(6, c)); w.rows = Math.max(1, Math.min(5, r))
            const f = freeNear(p.fx, p.fy, pxW(w.cols), pxH(w.rows), [id])
            if (f.fx !== p.fx || f.fy !== p.fy) { w.fx = f.fx; w.fy = f.fy; if (w.opts && w.opts.place) w.opts.place = "free" }
        })
    }
    function cycleSize(id) {
        mutate(l => {
            const w = l.find(x => x.id === id)
            if (!w) return
            const s = info(w.type).sizes
            const i = s.findIndex(z => z[0] === w.cols && z[1] === w.rows)
            const n = s[(i + 1) % s.length]
            const p = posOf(w), f = freeNear(p.fx, p.fy, pxW(n[0]), pxH(n[1]), [id])
            w.cols = n[0]; w.rows = n[1]; w.fx = f.fx; w.fy = f.fy
            if (f.fx !== p.fx || f.fy !== p.fy) { if (w.opts && w.opts.place) w.opts.place = "free" }
        })
    }
    // quiet: a ordem das camadas muda sem entrar no desfazer (o arrasto que a causou ja tem o proprio passo)
    function bringToFront(id, quiet) { mutate(l => { const i = l.findIndex(w => w.id === id); if (i >= 0 && i < l.length - 1) l.push(l.splice(i, 1)[0]) }, "front", quiet) }
    property string selected: ""          // widget com as opcoes abertas (inspetor na area de trabalho)
    property bool locked: Settings.desktopLocked   // trava o arrasto (salvo em Settings.desktopLocked)
    // selecao multipla (marquee / Ctrl+clique): ids; selected (inspetor) so quando e um
    property var selection: []
    property real gdx: 0                  // deslocamento do grupo durante o arrasto em grupo
    property real gdy: 0
    function inSel(id) { return selection.indexOf(id) >= 0 }
    function toggleSel(id) { selection = inSel(id) ? selection.filter(x => x !== id) : selection.concat([id]); selected = selection.length === 1 ? selection[0] : "" }
    function removeMany(ids) { selected = ""; selection = []; mutate(l => { for (const id of ids) { const i = l.findIndex(w => w.id === id); if (i >= 0) l.splice(i, 1) } }) }
    function setPosMany(ps, key) { mutate(l => { for (const p of ps) { const w = l.find(x => x.id === p.id); if (w) { w.fx = p.fx; w.fy = p.fy; if (w.opts && w.opts.place && w.opts.place !== "free") w.opts.place = "free" } } }, key) }
    onEditingChanged: if (!editing) { selection = []; undoS = []; redoS = []; galleryOpen = false; snapKey = "" }
    // liga/desliga um tipo (menu Widgets): se ja existe tira todos, senao poe um no tamanho padrao
    function hasType(t) { return (Settings.desktopWidgets || []).some(w => w.type === t) }
    function toggleType(t) { if (hasType(t)) mutate(l => { for (let i = l.length - 1; i >= 0; i--) if (l[i].type === t) l.splice(i, 1) }); else { const e = editing; add(t); editing = e; selected = "" } }

    // ---------------- posicao automatica e cor do texto (scripts/desk_place.py) ----------------
    // auto = { id: { fx, fy, lum } }: lugar escolhido pela analise do wallpaper e o brilho embaixo de cada widget
    property var auto: ({})
    property rect area: Qt.rect(0, 0, 1920, 1080)   // area livre (DesktopLayer informa)
    property size screenSize: Qt.size(1920, 1080)
    readonly property string analysisKey: Wallpaper.still + "|" + JSON.stringify((Settings.desktopWidgets || []).map(w => [w.id, w.cols, w.rows, w.fx, w.fy, opt(w, "place")])) + "|" + area
    onAnalysisKeyChanged: analyzeT.restart()
    Timer { id: analyzeT; interval: 400; onTriggered: root.analyze() }
    function posOf(w) {
        const a = auto[w.id]
        return (opt(w, "place") !== "free" && a && a.fx !== undefined) ? { fx: a.fx, fy: a.fy } : { fx: w.fx, fy: w.fy }
    }
    // A ocupacao depende do layout e da posicao automatica; mover o ponteiro reutiliza a mesma geometria.
    readonly property var occupied: {
        const out = []
        for (const w of Settings.desktopWidgets || []) {
            if ((w.type === "visualizer" && opt(w, "dock") === true) || (opt(w, "lock") && opt(w, "lockOnly"))) continue
            const s = sizeOf(w), p = posOf(w), q = placeIn(area, p.fx, p.fy, s.width, s.height)
            out.push({ id: w.id, x: q.x, y: q.y, right: q.x + s.width - 1, bottom: q.y + s.height - 1 })
        }
        return out
    }
    function analyze() {
        const ws = Settings.desktopWidgets || []
        if (!ws.length || Wallpaper.still === "") return
        const ar = area
        const g = gridIn(ar)
        const list = ws.map(w => {
            const s = sizeOf(w), q = placeIn(ar, w.fx, w.fy, s.width, s.height)
            return { id: w.id, w: s.width, h: s.height, cs: spanOf(s.width, true), rs: spanOf(s.height, false), mode: opt(w, "place"), x: q.x, y: q.y }
        })
        placer.command = ["python3", Quickshell.shellPath("scripts/desk_place.py"), Wallpaper.still, String(Math.round(screenSize.width)), String(Math.round(screenSize.height)),
            JSON.stringify({ area: [ar.x, ar.y, ar.width, ar.height], grid: g, widgets: list })]
        placer.running = false
        placer.running = true
    }
    Process {
        id: placer
        stdout: StdioCollector { onStreamFinished: { try { root.auto = JSON.parse(text) } catch (e) {} } }
    }

    // ---------------- presets ----------------
    // layouts prontos (so mudam os widgets): bons pontos de partida
    readonly property var builtins: [
        // exemplo da grade nova (13 x 7 em 1920 x 1080): um bloco 3 x 3 no canto e o relogio no meio, em cima.
        // As fracoes sao celulas: fx = coluna / (colunas - largura), fy = linha / (linhas - altura)
        { name: "Limpo", builtin: true, icon: "view_grid", data: { desktopWidgets: [
            { id: "b-system", type: "system", fx: 0, fy: 0, cols: 3, rows: 1, opts: { metrics: "hot" } },
            { id: "b-weather", type: "weather", fx: 0, fy: 0.2, cols: 2, rows: 2, opts: {} },
            { id: "b-cal", type: "calendar", fx: 2 / 12, fy: 1 / 6, cols: 1, rows: 1, opts: {} },
            { id: "b-media", type: "media", fx: 2 / 12, fy: 2 / 6, cols: 1, rows: 1, opts: {} },
            { id: "b-clock", type: "clock", fx: 0.5, fy: 0, cols: 3, rows: 1, opts: { style: "digital", seconds: false } }] } },
        { name: "Painel lateral", builtin: true, icon: "view_column", data: { desktopWidgets: [
            { id: "b-clock", type: "clock", fx: 0.03, fy: 0.04, cols: 2, rows: 1, opts: { style: "digital" } },
            { id: "b-weather", type: "weather", fx: 0.03, fy: 0.28, cols: 2, rows: 1, opts: {} },
            { id: "b-media", type: "media", fx: 0.03, fy: 0.52, cols: 2, rows: 1, opts: {} },
            { id: "b-system", type: "system", fx: 0.03, fy: 0.78, cols: 2, rows: 1, opts: {} }] } },
        { name: "Centro", builtin: true, icon: "alignCenter", data: { desktopWidgets: [
            { id: "b-clock", type: "clock", fx: 0.5, fy: 0.22, cols: 3, rows: 1, opts: { style: "daily", variant: "morning" } },
            { id: "b-media", type: "media", fx: 0.5, fy: 0.62, cols: 3, rows: 1, opts: { lyrics: true } }] } },
        { name: "Flor", builtin: true, icon: "flower", data: { desktopWidgets: [
            { id: "b-clock", type: "clock", fx: 0.96, fy: 0.06, cols: 2, rows: 2, opts: { style: "analog", dial: "full", sides: 9 } },
            { id: "b-weather", type: "weather", fx: 0.96, fy: 0.62, cols: 2, rows: 1, opts: {} },
            { id: "b-user", type: "user", fx: 0.96, fy: 0.9, cols: 2, rows: 1, opts: { avatarShape: "flower" } }] } },
        { name: "Foco", builtin: true, icon: "target", data: { desktopWidgets: [
            { id: "b-clock", type: "clock", fx: 0.5, fy: 0.08, cols: 3, rows: 1, opts: { style: "digital", seconds: false } },
            { id: "b-timer", type: "timer", fx: 0.3, fy: 0.55, cols: 2, rows: 2, opts: { mode: "pomodoro" } },
            { id: "b-todo", type: "todo", fx: 0.7, fy: 0.55, cols: 2, rows: 2, opts: {} }] } },
        { name: "Música", builtin: true, icon: "music", data: { desktopWidgets: [
            { id: "b-media", type: "media", fx: 0.5, fy: 0.3, cols: 3, rows: 2, opts: { lyrics: true } },
            { id: "b-visualizer", type: "visualizer", fx: 0.5, fy: 0.98, cols: 4, rows: 1, opts: { vstyle: "mirror" } }] } },
        { name: "Mesa", builtin: true, icon: "dashboard", data: { desktopWidgets: [
            { id: "b-user", type: "user", fx: 0.05, fy: 0.08, cols: 3, rows: 1, opts: {} },
            { id: "b-clock", type: "clock", fx: 0.95, fy: 0.08, cols: 2, rows: 2, opts: { style: "analog" } },
            { id: "b-notes", type: "notes", fx: 0.05, fy: 0.9, cols: 2, rows: 2, opts: {} },
            { id: "b-media", type: "media", fx: 0.5, fy: 0.92, cols: 2, rows: 2, opts: {} },
            { id: "b-calendar", type: "calendar", fx: 0.95, fy: 0.9, cols: 2, rows: 2, opts: {} }] } },
        { name: "end4", builtin: true, icon: "view_grid", data: { desktopWidgets: [
            { id: "e4-user", type: "user", fx: 0.03, fy: 0.08, cols: 2, rows: 2, opts: { look: "end4" } },
            { id: "e4-calendar", type: "calendar", fx: 0.03, fy: 0.92, cols: 2, rows: 2, opts: {} },
            { id: "e4-timer", type: "timer", fx: 0.5, fy: 0.08, cols: 3, rows: 1, opts: { look: "end4", mode: "all" } },
            { id: "e4-media", type: "media", fx: 0.5, fy: 0.94, cols: 3, rows: 1, opts: {} },
            { id: "e4-clock", type: "clock", fx: 0.97, fy: 0.06, cols: 2, rows: 2, opts: {} },
            { id: "e4-weather", type: "weather", fx: 0.97, fy: 0.5, cols: 2, rows: 1, opts: {} },
            { id: "e4-todo", type: "todo", fx: 0.97, fy: 0.94, cols: 2, rows: 2, opts: { look: "end4" } }] } },
        { name: "Vazio", builtin: true, icon: "broom", data: { desktopWidgets: [] } }
    ]
    readonly property var all: builtins.concat(Looks.list)
    property string lastApplied: ""

    // salvar / aplicar / editar: Looks.qml (os visuais guardam grupos escolhidos; os layouts prontos acima so os widgets)
    function save(name) { return Looks.save(name, Looks.defaultGroups()) }
    function overwrite(name) { Looks.overwrite(name) }
    function rename(name, to) { const r = Looks.rename(name, to); if (lastApplied === name) lastApplied = r; return r }
    function apply(name) { Looks.apply(name); lastApplied = name }

    IpcHandler {
        target: "desktop"
        function edit(): void { root.editing = !root.editing }
        function preset(name: string): void { root.apply(name) }
        function toggle(): void { Settings.desktopOn = !Settings.desktopOn }
        function peek(): void { root.peek = !root.peek }
        function add(type: string): void { Settings.desktopOn = true; root.add(type) }
        function lock(): void { Settings.desktopLocked = !Settings.desktopLocked }
        function select(id: string): void { root.editing = true; root.selected = id }   // abre as opcoes de um widget
        function menu(x: int, y: int): void { DeskMenu.show(x, y, "") }                   // menu de clique direito nesse ponto
        function menuclose(): void { DeskMenu.close() }
        function menucenter(): void { DeskMenu.show(root.screenSize.width / 2 - 145, root.screenSize.height / 2 - 160, "") }   // menu no meio da tela (atalho)
        function state(): string { return JSON.stringify({ editing: root.editing, selected: root.selected, locked: root.locked, peek: root.peek }) }
        function undo(): void { root.undo() }
        function redo(): void { root.redo() }
        function gallery(): void { root.editing = true; root.openGallery(-1, -1) }
        function tab(t: string): void { root.inspTab = t }
        function stop(): void { root.editing = false; root.selected = ""; root.peek = false }   // sai da edicao (testes)
    }
}
