// Os widgets da area de trabalho desenhados numa area (usado na area de trabalho e na tela de bloqueio).
// Cada widget: cartao (fundo fosco ou sem fundo), conteudo do tipo dele e, se editable, arrastar com encaixe,
// guias de centro e barra de ferramentas (tamanho, opcoes, remover). Posicao, tamanho e cantos animam (animacao
// "Widgets da area de trabalho"); widgets em posicao automatica vao para onde a analise do wallpaper mandar.
// Cor do texto automatica: sem fundo, clara ou escura conforme o brilho do wallpaper embaixo (DeskState.auto).
import Quickshell
import QtQuick
import QtQuick.Effects
import qs.config
import qs.ui
import qs.wallpaper

Item {
    id: view
    property rect area: Qt.rect(0, 0, width, height)
    property bool editable: false
    property bool lockMode: false          // so os widgets marcados "mostrar na tela de bloqueio"
    property bool darkBg: false            // fundo escurecido (tela de bloqueio): texto sempre claro nos sem fundo
    property alias count: rep.count
    function itemAt(i) { return rep.itemAt(i) }
    // fundo fosco: UMA textura do wallpaper desfocado, so existe se algum cartao visivel usa "frost"; cada cartao mostra a sua regiao
    readonly property bool anyFrost: {
        const l = Settings.desktopWidgets || []
        for (let i = 0; i < l.length; i++) {
            if (view.lockMode && !DeskState.opt(l[i], "lock")) continue
            const c = DeskState.cardDefaults[l[i].type] ?? "auto"
            if ((c === "auto" ? Settings.desktopCardStyle : c) === "frost") return true
        }
        return false
    }
    readonly property bool frostOk: frostLoader.status === Loader.Ready && Wallpaper.still !== ""
    readonly property var frostTex: frostLoader.item ? frostLoader.item.tex : null
    readonly property var frostSharp: frostLoader.item ? frostLoader.item.sharp : null
    readonly property vector2d frostTexel: frostLoader.item ? Qt.vector2d(1 / Math.max(1, frostLoader.item.width), 1 / Math.max(1, frostLoader.item.height)) : Qt.vector2d(0.0016, 0.0028)
    Loader {
        id: frostLoader
        active: view.anyFrost && view.visible && Wallpaper.still !== "" && view.width > 0
        sourceComponent: Item {
            id: fh
            property alias tex: ftex
            property alias sharp: fsrc   // sem o desfoque do fosco: o Liquid Glass desfoca de leve no shader e a refracao aparece
            width: 640; height: Math.max(1, Math.round(640 * view.height / Math.max(1, view.width)))
            // troca de wallpaper: o fosco fica no velho enquanto a transicao anda e, quando ela acaba, a imagem nova se funde por
            // cima (450 ms). Seguir a transicao quadro a quadro redesenhava a camada inteira dos widgets em cada quadro bem no
            // comeco pesado da troca (GPU ainda em economia): travava ~50 ms em metade das trocas. Dois slots que se alternam:
            // o da frente so muda depois que o de tras carregou (trocar o source no lugar deixava o fosco preto por alguns quadros)
            readonly property bool trans: Wallpaper.transTo !== ""
            Item {
                id: fimg
                anchors.fill: parent
                readonly property string want: "file://" + Wallpaper.still
                property bool aFront: true
                readonly property Image front: aFront ? ia : ib
                readonly property Image back: aFront ? ib : ia
                function sync() {
                    if (front.source.toString() === want) { if (!fade.running) back.opacity = 0; return }
                    if (fade.running) { if (back.source.toString() === want) return; fade.stop(); done() }   // uma troca mais nova: a anterior termina na hora
                    if (back.source.toString() !== want) back.source = want
                    if (back.status !== Image.Ready || fh.trans) { back.opacity = 0; return }
                    fade.target = back
                    fade.restart()
                }
                function done() { back.opacity = 1; aFront = !aFront; front.z = 0; back.z = 1; back.opacity = 0 }
                onWantChanged: sync()
                Component.onCompleted: ia.source = want   // valor inicial (sem binding: o slot nunca troca de imagem na frente)
                Connections { target: fh; function onTransChanged() { fimg.sync() } }
                NumberAnimation {
                    id: fade
                    property: "opacity"; from: 0; to: 1; duration: 450; easing.type: Easing.OutCubic
                    onFinished: fimg.done()
                }
                Image { id: ia; anchors.fill: parent; z: 0; sourceSize: Qt.size(640, 360); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; onStatusChanged: fimg.sync() }
                Image { id: ib; anchors.fill: parent; z: 1; opacity: 0; sourceSize: Qt.size(640, 360); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; onStatusChanged: fimg.sync() }
            }
            ShaderEffectSource { id: fsrc; sourceItem: fimg; hideSource: true; live: true }
            MultiEffect { id: fblur; anchors.fill: parent; source: fsrc; blurEnabled: true; blurMax: 64; blur: 1.0; autoPaddingEnabled: false }
            ShaderEffectSource { id: ftex; sourceItem: fblur; hideSource: true; live: true; visible: false; width: fh.width; height: fh.height }
        }
    }
    signal guides(bool gx, bool gy)
    // fim do arrasto em grupo: todos os selecionados ganham a mesma mudanca (uma gravacao so)
    function commitGroup(dx, dy) {
        const a = area, ps = [], ids = []
        for (let i = 0; i < rep.count; i++) { const it = rep.itemAt(i); if (it && DeskState.inSel(it.wid)) ids.push(it.wid) }
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i)
            if (!it || !DeskState.inSel(it.wid)) continue
            const t = DeskState.snapIn(a, it.bx + dx, it.by + dy, it.width, it.height)
            const f = DeskState.freeNear(t.fx, t.fy, it.width, it.height, ids)
            ps.push({ id: it.wid, fx: f.fx, fy: f.fy })
        }
        DeskState.setPosMany(ps)
    }
    function finishDying(id) {
        for (let i = 0; i < slots.count; i++) if (slots.get(i).wid === id) { if (slots.get(i).dying) slots.remove(i); return }
    }

    // lista estavel de ids: quem continua no layout nao e recriado (assim pode animar ate o novo lugar)
    ListModel { id: slots }
    // tela de bloqueio: so os marcados; area de trabalho: some quem e "so na tela de bloqueio" (menos editando, para achar e mexer)
    readonly property var wanted: (Settings.desktopWidgets || []).filter(w => view.lockMode ? DeskState.opt(w, "lock")
        : !(DeskState.opt(w, "lock") && DeskState.opt(w, "lockOnly")) || (view.editable && DeskState.editing)).map(w => w.id)
    onWantedChanged: sync()
    function sync() {
        const ids = wanted
        // quem saiu da lista some com animacao (dying) e so depois e removido
        for (let i = slots.count - 1; i >= 0; i--) {
            const keep = ids.includes(slots.get(i).wid)
            if (!keep && !slots.get(i).dying) slots.setProperty(i, "dying", true)
            else if (keep && slots.get(i).dying) slots.setProperty(i, "dying", false)
        }
        const have = []
        for (let i = 0; i < slots.count; i++) have.push(slots.get(i).wid)
        for (const id of ids) if (!have.includes(id)) slots.append({ wid: id, dying: false })
    }
    Component.onCompleted: sync()

    // destino do arrasto: a celula onde o widget vai cair (so na edicao da area de trabalho)
    Rectangle {
        visible: view.editable && DeskState.dragging !== "" && DeskState.ghost.width > 0
        x: DeskState.ghost.x; y: DeskState.ghost.y; width: DeskState.ghost.width; height: DeskState.ghost.height
        radius: 22
        color: Theme.tint(0.12)
        border.width: 1.5; border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)   // acento: a celula-destino tambem aparece sobre wallpaper claro
        Behavior on x { enabled: visible; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: visible; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }
    Repeater {
        id: rep
        model: slots
        delegate: Item {
            id: card
            required property string wid
            required property int index
            required property bool dying
            readonly property var wNow: { Settings.desktopWidgets; return DeskState.find(wid) }
            property var wKeep: null          // ultimo estado: o widget continua desenhado enquanto some
            onWNowChanged: if (wNow) wKeep = wNow
            readonly property var w: wNow ?? wKeep
            // fundo: o global (fosco ou sem fundo); relogio, texto, visualizador e imagem ficam sempre soltos no wallpaper
            readonly property string cardStyle: { const c = w ? (DeskState.cardDefaults[w.type] ?? "auto") : "auto"; return c === "auto" ? Settings.desktopCardStyle : c }
            // arrastando a alca do canto: dw/dh valem ate soltar
            property real dw: -1
            property real dh: -1
            property bool resizing: false
            property int pvC: 0               // contorno do tamanho (alca): colunas e linhas, 0 = nao esta arrastando
            property int pvR: 0
            readonly property bool docked: !!w && w.type === "visualizer" && DeskState.opt(w, "dock") === true
            readonly property real freeSz: w && w.type === "image" && DeskState.opt(w, "kind") === "photo" ? DeskState.opt(w, "size") : 0
            readonly property real tw: docked ? view.area.width : dw > 0 ? dw : freeSz > 0 ? freeSz : (w ? DeskState.pxW(w.cols) : 150)
            readonly property real th: dh > 0 ? dh : freeSz > 0 ? freeSz : (w ? DeskState.pxH(w.rows) : 150)
            readonly property var pos: w ? (DeskState.auto, DeskState.posOf(w)) : ({ fx: 0, fy: 0 })
            // lugar na grade (DeskState.placeIn): a celula mais perto da fracao guardada
            readonly property point cell: DeskState.placeIn(view.area, pos.fx, pos.fy, tw, th)
            readonly property real bx: docked ? view.area.x : cell.x
            readonly property real by: docked ? view.area.y + view.area.height - th : cell.y
            property real ox: 0
            property real oy: 0
            property bool moving: false
            // arrasto em grupo: quem esta selecionado junto acompanha o widget arrastado
            readonly property bool follower: DeskState.editing && DeskState.dragging !== "" && DeskState.dragging !== wid && DeskState.inSel(wid) && DeskState.inSel(DeskState.dragging)
            x: bx + (follower ? DeskState.gdx : ox); y: by + (follower ? DeskState.gdy : oy)
            width: tw; height: th
            z: (Settings.desktopWidgets || []).findIndex(x => x.id === wid) + (moving ? 100 : 0) + (DeskState.selected === wid || DeskState.inSel(wid) ? 50 : 0)
            Behavior on x { enabled: !card.moving && !card.resizing && !card.follower; MotionAnim { use: "desktop" } }
            Behavior on y { enabled: !card.moving && !card.resizing && !card.follower; MotionAnim { use: "desktop" } }
            // troca de tamanho: transicao curta (a mola da animacao "desktop" deixava o redimensionar lento)
            Behavior on width { enabled: !card.resizing; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on height { enabled: !card.resizing; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            property real born: 0
            Component.onCompleted: { wKeep = wNow; born = 1 }
            onDyingChanged: born = dying ? 0 : 1
            Timer { interval: 340; running: card.dying; onTriggered: view.finishDying(card.wid) }
            Behavior on born { NumberAnimation { duration: Motion.durationOf("desktop", false) + 120; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            opacity: Math.max(0, Math.min(1, born)) * (!view.lockMode && w && DeskState.opt(w, "lock") && DeskState.opt(w, "lockOnly") ? 0.45 : 1)   // so da tela de bloqueio: apagado editando
            scale: Math.max(0.5, 0.85 + 0.15 * born) * (moving ? 1.05 : 1)
            Behavior on scale { enabled: card.born >= 1; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            // ---- cores do conteudo ----
            // cor global (pagina Area de trabalho): primary = a familia principal do tema (cartao no tom suave, texto e destaques
            // na cor); neutral = so o texto do tema; auto = claro/escuro pelo brilho do wallpaper embaixo. Cada widget recebe fg,
            // dim, ac (destaque), ac2 (cor companheira, ex.: ponteiro dos minutos), cont (versao suave, ex.: a flor) e contInk.
            readonly property real lum: { const a = DeskState.auto[wid]; return a && a.lum !== undefined ? a.lum : 0.3 }
            readonly property string tone: Settings.desktopTone
            readonly property bool fam: tone === "primary"
            readonly property var pal: Theme.family("primary")
            readonly property bool bare: cardStyle === "none"
            readonly property bool frosted: cardStyle === "frost" && view.frostOk && !!view.frostTex
            readonly property bool glassy: cardStyle === "frost" && !frosted   // fosco sem wallpaper cai no vidro
            // Liquid Glass: o fosco vira a lente (shaders/deskliquid.frag) com a refracao da borda e a luz na cor da paleta
            readonly property bool liquid: frosted && Settings.materialEff === "liquid"
            readonly property bool light: lum > 0.62 && !view.darkBg   // wallpaper claro embaixo: texto escuro
            readonly property color ink: light ? "#16151b" : "#f6f3fa"
            // sobre wallpaper claro (sem fundo) as cores da paleta escurecem para continuar legiveis
            function wallSafe(c) { return bare && light ? Qt.darker(c, 1.9) : c }
            readonly property color fgT: fam ? (bare ? (light ? Qt.darker(pal.main, 2.4) : pal.contInk) : pal.contInk) : bare ? ink : Theme.text
            readonly property color acT: tone === "neutral" ? fgT
                : fam ? wallSafe(pal.main)
                : bare ? (light ? Qt.darker(Theme.accent, 1.8) : Qt.lighter(Theme.accent, 1.1)) : Theme.accent
            readonly property color ac2T: tone === "neutral" ? Qt.rgba(fgT.r, fgT.g, fgT.b, 0.7) : wallSafe(pal.pair)
            readonly property color contT: tone === "neutral" ? Theme.card : (bare && light ? Qt.lighter(pal.cont, 1.6) : pal.cont)
            readonly property color contInkT: tone === "neutral" ? Theme.text : (bare && light ? Qt.darker(pal.main, 2.2) : pal.contInk)
            // cores que o conteudo usa: animadas (o tema troca passo a passo; a cor pelo brilho do wallpaper chega um pouco
            // depois da troca de wallpaper e antes pulava de uma vez entre claro e escuro)
            property color fg: fgT
            property color ac: acT
            property color ac2: ac2T
            property color cont: contT
            property color contInk: contInkT
            Behavior on fg { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on ac { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on ac2 { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on cont { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on contInk { ColorAnimation { duration: 700; easing.type: Easing.OutCubic } }
            readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.68)
            // fundo do cartao: no tom do tema usa a versao suave da familia
            readonly property color cardBase: fam ? pal.cont : Theme.bg
            readonly property real cardA: Settings.desktopCard / 100
            readonly property real cardR: Math.min(22, Math.min(width, height) * 0.2)
            // o que o conteudo recebe do cartao (cor de base e raio dele)
            readonly property var compo: ({ cardBase: Qt.rgba(cardBase.r, cardBase.g, cardBase.b, 1), radius: cardR })

            // cartao e vidro: sombra opcional por baixo (pagina Aparencia > Sombras e brilhos)
            RectangularShadow {
                anchors.fill: bg
                visible: Settings.desktopShadow && Settings.desktopShadowCards && !card.bare
                radius: bg.radius
                blur: 6 + Settings.desktopShadowSize * 0.4
                spread: 0
                offset.y: DeskState.shadowOffset(card.light) * 2
                color: DeskState.shadowColor(card.light)
            }
            // cartao dividido em celulas (o conteudo informa "cells", ex.: sistema em blocos): cada celula ganha a propria face
            readonly property var cells: content.item && content.item.cells ? content.item.cells : null
            // a tinta do cartao sobre o wallpaper desfocado: um pouco leitosa, puxando para a luz do vidro da paleta (Theme.glow)
            readonly property color glassTint: Theme.glow(Qt.rgba(card.cardBase.r, card.cardBase.g, card.cardBase.b, Math.max(0.28, card.cardA * 0.8)), 0.07)
            readonly property color liquidRim: Qt.rgba(Theme.glassLight.r, Theme.glassLight.g, Theme.glassLight.b, Math.min(1, Settings.liquidRim / 100 * 2))
            // a refracao da borda na escala do cartao (Configuracoes > Material > Distorcao); 100 px num cartao de 400 px
            function refrFor(w: real, h: real): real { return Settings.liquidDistort / 100 * 100 * Math.max(0.15, Math.min(1, Math.min(w, h) / 400)) }
            readonly property color faceColor: card.glassy ? Qt.rgba(card.cardBase.r, card.cardBase.g, card.cardBase.b, Math.max(0.32, card.cardA * 0.55)) : "transparent"
            readonly property color faceBorder: card.glassy ? Qt.rgba(1, 1, 1, 0.14) : card.frosted ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6)
            Rectangle {
                id: bg
                anchors.fill: parent
                radius: card.cardR
                color: card.cells ? "transparent" : card.faceColor
                border.width: card.bare || card.cells || card.frosted || card.glassy ? 0 : 1   // no fosco a borda e o fio de luz (GlassRim abaixo)
                border.color: card.faceBorder
                clip: !card.bare
                Behavior on radius { MotionAnim { use: "desktop" } }
                Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 220 } }
                // vidro como lente: bruma, brilho diagonal e aro de luz (so estatico, so no estilo vidro)
                // fosco: a regiao do cartao na textura compartilhada, tingida com a cor do cartao (um ShaderEffect pequeno, sem camada propria)
                Repeater {
                    model: card.cells && !card.bare ? card.cells.length : 0
                    delegate: Rectangle {
                        required property int index
                        readonly property rect r: card.cells[index] ?? Qt.rect(0, 0, 0, 0)
                        x: r.x; y: r.y; width: r.width; height: r.height
                        radius: Math.min(card.cardR, Math.min(width, height) / 2)
                        color: card.faceColor
                        border.width: 0
                        ShaderEffect {
                            anchors.fill: parent
                            visible: card.frosted
                            property var source: card.frosted ? (card.liquid ? view.frostSharp : view.frostTex) : null
                            property vector4d region: Qt.vector4d((card.x + parent.x) / Math.max(1, view.width), (card.y + parent.y) / Math.max(1, view.height), parent.width / Math.max(1, view.width), parent.height / Math.max(1, view.height))
                            property color tint: card.glassTint
                            property vector2d size: Qt.vector2d(width, height)
                            property real radius: parent.radius
                            property color rim: card.liquidRim
                            property real refr: card.refrFor(width, height)
                            property vector2d texel: view.frostTexel
                            property real soft: Settings.liquidBlur / 100 * 1.6
                            fragmentShader: Qt.resolvedUrl(card.liquid ? "../shaders/deskliquid.frag.qsb" : "../shaders/frost.frag.qsb")
                        }
                        GlassRim { anchors.fill: parent; radius: parent.radius; visible: !card.liquid }
                    }
                }
                ShaderEffect {
                    anchors.fill: parent
                    visible: card.frosted && !card.cells
                    property var source: card.frosted ? (card.liquid ? view.frostSharp : view.frostTex) : null
                    property vector4d region: Qt.vector4d(card.x / Math.max(1, view.width), card.y / Math.max(1, view.height), card.width / Math.max(1, view.width), card.height / Math.max(1, view.height))
                    property color tint: card.glassTint
                    property vector2d size: Qt.vector2d(width, height)
                    property real radius: bg.radius
                    property color rim: card.liquidRim
                    property real refr: card.refrFor(width, height)
                            property vector2d texel: view.frostTexel
                            property real soft: Settings.liquidBlur / 100 * 1.6
                    fragmentShader: Qt.resolvedUrl(card.liquid ? "../shaders/deskliquid.frag.qsb" : "../shaders/frost.frag.qsb")
                }
                // fio de luz do vidro fosco (o mesmo das janelas): degrade do alto a esquerda, cintilos e brilho de cima. No Liquid Glass a
                // lente desenha a propria linha de luz
                GlassRim { anchors.fill: parent; radius: bg.radius; visible: (card.frosted || card.glassy) && !card.cells && !card.liquid && strength > 0.01 }
                Loader {
                    anchors.fill: parent
                    active: card.glassy && !card.cells
                    sourceComponent: Item {
                        Rectangle { anchors.fill: parent; radius: bg.radius
                            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10) } GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.02) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.06) } } }
                        Rectangle { x: parent.width * 0.08; y: 1; width: parent.width * 0.84; height: Math.min(parent.height * 0.4, 40); radius: height / 2
                            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.16) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) } } }
                    }
                }
                Loader {
                    id: content
                    anchors.fill: parent
                    anchors.margins: content.item && content.item.pad !== undefined && content.item.pad >= 0 ? content.item.pad : card.bare ? 4 : 14
                    sourceComponent: DeskWidgets.component(card.w ? card.w.type : "")
                    asynchronous: true   // varios widgets novos (preset, inicio) entram em quadros seguidos em vez de travar
                    onLoaded: card.feed()
                    // sem fundo: sombra suave para ler em cima de qualquer wallpaper
                    // (menos nos que tem fundo proprio, como o relogio flor: a sombra virava uma copia da forma por baixo, e nos que
                    // desligaram a sombra nas opcoes, como o Texto: noShadow)
                    layer.enabled: card.bare && Settings.desktopShadow && !(content.item && (content.item.ownBackground || content.item.noShadow))
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: DeskState.shadowColor(card.light); shadowBlur: DeskState.shadowBlur(card.light); shadowVerticalOffset: DeskState.shadowOffset(card.light); blurMax: 32 }
                }
            }
            function feed() {
                const it = content.item
                if (!it || !w) return
                it.cols = w.cols; it.rows = w.rows
                // na tela de bloqueio o relogio pode ter outro estilo
                const ls = view.lockMode ? DeskState.opt(w, "lockStyle") : undefined
                it.opts = ls && ls !== "same" ? Object.assign({}, w.opts || {}, { style: ls }) : (w.opts || {})
                if (it.posX !== undefined) it.posX = Qt.binding(() => card.pos.fx)
                if (it.wid !== undefined) it.wid = wid
                if (it.locked !== undefined) it.locked = view.lockMode
                if (it.fg !== undefined) { it.fg = Qt.binding(() => card.fg); it.dim = Qt.binding(() => card.dim); it.ac = Qt.binding(() => card.ac) }
                if (it.ac2 !== undefined) it.ac2 = Qt.binding(() => card.ac2)
                if (it.cont !== undefined) { it.cont = Qt.binding(() => card.cont); it.contInk = Qt.binding(() => card.contInk) }
                if (it.bare !== undefined) it.bare = Qt.binding(() => card.bare)
                if (it.comp !== undefined) it.comp = Qt.binding(() => card.compo)
                if (it.deskRect !== undefined) it.deskRect = Qt.binding(() => Qt.rect(card.x, card.y, view.width, view.height))
            }
            onWChanged: feed()

            // fora da edicao: clique direito abre o menu (na area de trabalho)
            MouseArea {
                anchors.fill: parent
                enabled: view.editable && !DeskState.editing
                acceptedButtons: Qt.RightButton
                onClicked: m => {
                    // o widget pode tratar o clique direito (ex.: zerar o tile do timer); Ctrl+clique direito abre o menu mesmo assim
                    const it = content.item
                    if (it && it.rightClick && !(m.modifiers & Qt.ControlModifier)) { const q = mapToItem(it, m.x, m.y); if (it.rightClick(q.x, q.y)) return }
                    const p = mapToItem(view, m.x, m.y); DeskMenu.show(p.x, p.y, card.wid)
                }
            }

            // ---- edicao ----
            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: bg.radius + 3
                color: card.moving ? Theme.tint(0.1) : "transparent"
                border.width: DeskState.selected === card.wid || DeskState.inSel(card.wid) ? 3 : 2
                border.color: Theme.accent
                opacity: view.editable && DeskState.editing ? (dragArea.containsMouse || card.moving || card.follower || DeskState.selected === card.wid || DeskState.inSel(card.wid) ? 1 : 0.5) : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }
            // ---- arrasto (edicao: MouseArea; fora dela: DragHandler, que so assume depois de mover um pouco) ----
            property bool didDrag: false
            function dragStart(ctrl) {
                if (DeskState.locked) return
                if (DeskState.editing && !ctrl && !DeskState.inSel(wid)) DeskState.selection = [wid]
                DeskState.ghost = Qt.rect(card.bx, card.by, card.width, card.height)   // antes de aparecer: nao desliza do arrasto anterior
                card.moving = true; DeskState.dragging = wid; DeskState.gdx = 0; DeskState.gdy = 0
            }
            // o widget segue o mouse solto; o destino (celula livre mais perto, ou o centro da area) aparece por baixo
            property var tgt: null
            function dragMove(dx, dy) {
                if (!card.moving) return
                if (!didDrag && Math.abs(dx) + Math.abs(dy) > 4) {
                    didDrag = true
                    // so passa para a frente quando o arrasto comeca de verdade (um clique de selecao nao grava nada nem entra no desfazer)
                    const l = Settings.desktopWidgets || []
                    if (l.length && l[l.length - 1].id !== wid) DeskState.bringToFront(wid, true)
                }
                const a = view.area
                const nx = Math.max(a.x, Math.min(a.x + a.width - card.width, card.bx + dx))
                const ny = Math.max(a.y, Math.min(a.y + a.height - card.height, card.by + dy))
                const t = DeskState.snapIn(a, nx, ny, card.width, card.height)
                const grp = DeskState.editing && DeskState.selection.length > 1 && DeskState.inSel(card.wid)
                const f = grp ? t : DeskState.freeNear(t.fx, t.fy, card.width, card.height, [card.wid])
                card.tgt = f
                const q = DeskState.placeIn(a, f.fx, f.fy, card.width, card.height)
                DeskState.ghost = Qt.rect(q.x, q.y, card.width, card.height)
                view.guides(t.cx && f.fx === 0.5, t.cy && f.fy === 0.5)
                card.ox = nx - card.bx; card.oy = ny - card.by
                DeskState.gdx = card.ox; DeskState.gdy = card.oy
            }
            function dragEnd() {
                if (!card.moving) return
                if (didDrag && card.tgt) {
                    const q = DeskState.placeIn(view.area, card.tgt.fx, card.tgt.fy, card.width, card.height)
                    if (DeskState.editing && DeskState.selection.length > 1 && DeskState.inSel(card.wid)) view.commitGroup(q.x - card.bx, q.y - card.by)
                    else DeskState.setPos(card.wid, card.tgt.fx, card.tgt.fy)
                }
                card.tgt = null
                card.ox = 0; card.oy = 0
                card.moving = false; DeskState.dragging = ""; DeskState.gdx = 0; DeskState.gdy = 0
                view.guides(false, false)
            }
            DragHandler {
                enabled: view.editable && !DeskState.editing && Settings.desktopAlwaysDrag && !DeskState.locked
                target: null
                dragThreshold: 10
                acceptedButtons: Qt.LeftButton
                onActiveChanged: {
                    if (active) { card.didDrag = false; card.dragStart(false) }
                    else { card.dragEnd() }
                }
                onCentroidChanged: if (active) card.dragMove(centroid.scenePosition.x - centroid.scenePressPosition.x, centroid.scenePosition.y - centroid.scenePressPosition.y)
            }
            MouseArea {
                id: dragArea
                anchors.fill: parent
                enabled: view.editable && DeskState.editing
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: card.moving && !DeskState.locked ? Qt.ClosedHandCursor : Qt.ArrowCursor
                property real sx: 0
                property real sy: 0
                property bool ctrl: false
                onPressed: m => {
                    if (m.button === Qt.RightButton) { const q = mapToItem(view, m.x, m.y); DeskMenu.show(q.x, q.y, card.wid); return }
                    const p = mapToItem(view, m.x, m.y); sx = p.x; sy = p.y; card.didDrag = false
                    ctrl = (m.modifiers & Qt.ControlModifier) !== 0
                    card.dragStart(ctrl)
                }
                onPositionChanged: m => {
                    if (!pressed || !card.moving) return
                    const p = mapToItem(view, m.x, m.y)
                    card.dragMove(p.x - sx, p.y - sy)
                }
                onReleased: m => {
                    if (m.button === Qt.RightButton) return
                    const was = card.didDrag
                    card.dragEnd()
                    if (was) return
                    if (ctrl) DeskState.toggleSel(card.wid)                       // Ctrl+clique: poe/tira da selecao
                    else if (DeskState.selected === card.wid) { DeskState.selected = ""; DeskState.selection = [] }
                    else { DeskState.selected = card.wid; DeskState.selection = [card.wid] }   // clique: abre as opcoes
                }
                onDoubleClicked: { if (card.w && card.w.type === "image" && DeskState.opt(card.w, "kind") === "sticker" && DeskState.opt(card.w, "tilt") !== 0) { DeskState.setOpt(card.wid, "tilt", 0); return }
                    DeskState.selected = card.wid; DeskState.selection = [card.wid] }
            }
            // ---- alca do canto: tamanho arrastando (imagem: livre; os outros encaixam na grade) ----
            Rectangle {
                id: rsz
                readonly property bool free: card.w ? !!DeskState.info(card.w.type).free : false
                anchors { right: parent.right; bottom: parent.bottom; margins: -8 }
                width: 16; height: 16; radius: 8
                z: 20
                color: rszM.pressed ? Theme.accent : Theme.bg
                border.width: 1; border.color: Theme.accent
                scale: rszM.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                opacity: view.editable && DeskState.editing && !DeskState.locked && !card.moving && (dragArea.containsMouse || rszM.containsMouse || rszM.pressed || card.resizing || DeskState.selected === card.wid) ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                MouseArea {
                    id: rszM
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.SizeFDiagCursor
                    property real sx: 0
                    property real sy: 0
                    property real sw: 0
                    property real sh: 0
                    property real x0: 0
                    property real y0: 0
                    function cellsW(px) { return (px + DeskState.gap) / (DeskState.cellW + DeskState.gap) }
                    function cellsH(px) { return (px + DeskState.gap) / (DeskState.cellH + DeskState.gap) }
                    onPressed: m => {
                        const p = mapToItem(view, m.x, m.y); sx = p.x; sy = p.y; sw = card.width; sh = card.height; x0 = card.x; y0 = card.y
                        card.pvC = 0; card.pvR = 0
                        if (rsz.free) card.resizing = true
                    }
                    onPositionChanged: m => {
                        if (!pressed) return
                        const p = mapToItem(view, m.x, m.y), a = view.area
                        if (!rsz.free) {
                            // tamanhos permitidos do catalogo: o contorno mostra o mais proximo do arrastado
                            const rw = sw + p.x - sx, rh = sh + p.y - sy
                            let best = -1, bd = 1e9
                            const ss = Array.from(DeskState.info(card.w.type).sizes)
                            for (let i = 0; i < ss.length; i++) {
                                const d = Math.hypot(rw - DeskState.pxW(ss[i][0]), rh - DeskState.pxH(ss[i][1]))
                                if (d < bd) { bd = d; best = i }
                            }
                            if (best >= 0) { card.pvC = ss[best][0]; card.pvR = ss[best][1] }
                            return
                        }
                        let c = cellsW(Math.max(60, Math.min(a.x + a.width - x0, sw + p.x - sx)))
                        let r = cellsH(Math.max(60, Math.min(a.y + a.height - y0, sh + p.y - sy)))
                        c = Math.max(0.5, Math.round(c * 20) / 20)
                        r = Math.max(0.5, Math.round(r * 20) / 20)
                        card.dw = DeskState.pxW(Math.min(6, c)); card.dh = DeskState.pxH(Math.min(5, r))
                        card.ox = x0 - card.bx; card.oy = y0 - card.by   // canto de cima parado
                    }
                    onReleased: {
                        if (!rsz.free) {
                            if (card.pvC > 0 && (card.pvC !== card.w.cols || card.pvR !== card.w.rows)) {
                                // canto de cima/esquerda parado (como o contorno): a posicao e fracao da sobra, entao recalcula fx/fy
                                const a = view.area, nw = DeskState.pxW(card.pvC), nh = DeskState.pxH(card.pvR)
                                const t = DeskState.snapIn(a, Math.min(x0, a.x + a.width - nw), Math.min(y0, a.y + a.height - nh), nw, nh)
                                const f = DeskState.freeNear(t.fx, t.fy, nw, nh, [card.wid])
                                DeskState.setGeom(card.wid, card.pvC, card.pvR, f.fx, f.fy)
                            }
                            card.pvC = 0; card.pvR = 0
                            return
                        }
                        if (card.dw < 0 || card.dh < 0) { card.resizing = false; return }   // clicou na alca sem arrastar: o tamanho nao muda
                        const a = view.area, c = cellsW(card.dw), r = cellsH(card.dh)
                        const t = DeskState.snapIn(a, x0, y0, card.dw, card.dh), f = DeskState.freeNear(t.fx, t.fy, card.dw, card.dh, [card.wid])
                        DeskState.setGeom(card.wid, Math.round(c * 100) / 100, Math.round(r * 100) / 100, f.fx, f.fy)
                        card.dw = -1; card.dh = -1; card.ox = 0; card.oy = 0
                        Qt.callLater(() => card.resizing = false)
                    }
                }
            }
            // contorno do tamanho que a alca vai aplicar ao soltar
            Rectangle {
                visible: card.pvC > 0
                width: card.pvC > 0 ? DeskState.pxW(card.pvC) : 0; height: card.pvC > 0 ? DeskState.pxH(card.pvR) : 0
                radius: bg.radius; color: Theme.tint(0.08); border.width: 2; border.color: Theme.accent
                z: 19
            }
            // ---- alca de girar (imagem: foto e adesivo): arraste em volta do centro ----
            Item {
                id: rot
                readonly property bool can: card.w && card.w.type === "image" && ["photo", "sticker"].indexOf(DeskState.opt(card.w, "kind")) >= 0
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 2 }
                width: 24; height: 34
                z: 20
                opacity: rot.can && view.editable && DeskState.editing && !DeskState.locked && !card.moving && (dragArea.containsMouse || rotM.containsMouse || rotM.pressed || DeskState.selected === card.wid) ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: 1; height: 12; color: Theme.accent }
                Rectangle {
                    width: 24; height: 24; radius: 12
                    color: rotM.pressed ? Theme.accent : Theme.bg
                    border.width: 1; border.color: Theme.accent
                    scale: rotM.pressed ? 0.92 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    UiIcon { anchors.centerIn: parent; name: "rotate"; size: 13; color: rotM.pressed ? Theme.accentText : Theme.accent }
                    UiText { visible: rotM.pressed; anchors { left: parent.right; leftMargin: 6; verticalCenter: parent.verticalCenter } text: Math.round(rotM.angle) + "°"
                        color: Theme.text; font.pixelSize: 12; font.weight: Font.Bold; style: Text.Outline; styleColor: Theme.bg }
                }
                MouseArea {
                    id: rotM
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.SizeAllCursor
                    property real angle: 0
                    onPositionChanged: m => {
                        if (!pressed) return
                        const p = mapToItem(card, m.x, m.y)
                        let a = Math.atan2(p.x - card.width / 2, card.height / 2 - p.y) * 180 / Math.PI
                        if (Math.abs(a) < 4) a = 0                                // encaixa no reto
                        angle = Math.max(-180, Math.min(180, Math.round(a)))
                        if (content.item) content.item.opts = Object.assign({}, card.w.opts || {}, { tilt: angle })   // ao vivo, sem gravar
                    }
                    onPressed: angle = card.w ? DeskState.opt(card.w, "tilt") : 0
                    onReleased: DeskState.setOpt(card.wid, "tilt", angle)
                }
            }
            // chip de acoes do widget escolhido: logo acima dele (abaixo se nao houver espaco)
            Rectangle {
                id: chip
                readonly property bool want: view.editable && DeskState.editing && DeskState.selected === card.wid && !card.moving
                property real k: want ? 1 : 0
                Behavior on k { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                readonly property bool above: card.y > 56
                visible: k > 0
                opacity: k
                anchors.right: parent.right
                y: above ? -height - 10 + (1 - k) * 6 : parent.height + 10 - (1 - k) * 6
                width: crow.implicitWidth + 12; height: 34; radius: 17
                color: Theme.bg
                border.width: 1; border.color: Theme.border
                Row {
                    id: crow
                    anchors.centerIn: parent
                    spacing: 2
                    Rectangle {
                        visible: !DeskState.locked
                        height: 28; width: sz.implicitWidth + 24; radius: 14
                        color: szm.containsMouse ? Theme.cardHi : "transparent"
                        scale: szm.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        UiText { id: sz; anchors.centerIn: parent; text: card.w ? Math.round(card.w.cols * 10) / 10 + "×" + Math.round(card.w.rows * 10) / 10 : ""; color: Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                        MouseArea { id: szm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: DeskState.cycleSize(card.wid) }
                    }
                    Repeater {
                        model: [["tune", () => DeskState.inspOpen = !DeskState.inspOpen, false, "Opções"], ["cards", () => DeskState.duplicate(card.wid), false, "Duplicar"], ["trash", () => DeskState.remove(card.wid), true, "Remover"]]
                        delegate: Rectangle {
                            required property var modelData
                            width: 28; height: 28; radius: 14
                            color: tbm.containsMouse ? (modelData[2] ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18) : Theme.cardHi) : "transparent"
                            scale: tbm.pressed ? 0.92 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            UiIcon { anchors.centerIn: parent; name: modelData[0]; size: 16; color: modelData[2] ? Theme.danger : (modelData[0] === "tune" && DeskState.inspOpen ? Theme.accent : (tbm.containsMouse ? Theme.text : Theme.muted)) }
                            MouseArea { id: tbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData[1]() }
                        }
                    }
                }
            }
        }
    }
}
