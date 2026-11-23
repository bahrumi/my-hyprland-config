// Os widgets da area de trabalho desenhados numa area (usado na area de trabalho e na tela de bloqueio).
// Cada widget: cartao (fundo Cartao / Vidro / Sem fundo), conteudo do tipo dele e, se editable, arrastar com encaixe,
// guias de centro e barra de ferramentas (tamanho, opcoes, remover). Posicao, tamanho e cantos animam (animacao
// "Widgets da area de trabalho"); widgets em posicao automatica vao para onde a analise do wallpaper mandar.
// Cor do texto automatica: sem fundo, clara ou escura conforme o brilho do wallpaper embaixo (DeskState.auto).
import Quickshell
import QtQuick
import QtQuick.Effects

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
            const c = DeskState.opt(l[i], "card")
            if ((c === "auto" ? Settings.desktopCardStyle : c) === "frost") return true
        }
        return false
    }
    readonly property bool frostOk: frostLoader.status === Loader.Ready && Wallpaper.still !== ""
    readonly property var frostTex: frostLoader.item ? frostLoader.item.tex : null
    Loader {
        id: frostLoader
        active: view.anyFrost && view.visible && Wallpaper.still !== "" && view.width > 0
        sourceComponent: Item {
            id: fh
            property alias tex: ftex
            width: 640; height: Math.max(1, Math.round(640 * view.height / Math.max(1, view.width)))
            // durante a troca de wallpaper: a imagem velha embaixo e a nova por cima, no ritmo da transicao. Dois slots que
            // se alternam: o da frente so muda depois que o de tras carregou (trocar o source no lugar deixava o fosco preto
            // por alguns quadros enquanto a imagem carregava)
            readonly property bool trans: Wallpaper.transTo !== ""
            Item {
                id: fimg
                anchors.fill: parent
                readonly property string want: "file://" + (fh.trans ? Wallpaper.stillOf(Wallpaper.transTo) : Wallpaper.still)
                property bool aFront: true
                readonly property Image front: aFront ? ia : ib
                readonly property Image back: aFront ? ib : ia
                function sync() {
                    if (front.source.toString() === want) { back.opacity = 0; return }
                    if (back.source.toString() !== want) back.source = want
                    if (back.status !== Image.Ready) { back.opacity = 0; return }
                    if (fh.trans) back.opacity = Wallpaper.transProg
                    else { back.opacity = 1; aFront = !aFront; front.z = 0; back.z = 1; back.opacity = 0 }
                }
                onWantChanged: sync()
                Component.onCompleted: ia.source = want   // valor inicial (sem binding: o slot nunca troca de imagem na frente)
                Connections { target: Wallpaper; function onTransProgChanged() { if (fh.trans) fimg.sync() } }
                Connections { target: fh; function onTransChanged() { fimg.sync() } }
                Image { id: ia; anchors.fill: parent; z: 0; sourceSize: Qt.size(640, 360); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; onStatusChanged: fimg.sync() }
                Image { id: ib; anchors.fill: parent; z: 1; opacity: 0; sourceSize: Qt.size(640, 360); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; onStatusChanged: fimg.sync() }
            }
            ShaderEffectSource { id: fsrc; sourceItem: fimg; hideSource: true; live: true }
            MultiEffect { id: fblur; anchors.fill: parent; source: fsrc; blurEnabled: true; blurMax: 64; blur: 1.0; autoPaddingEnabled: false }
            ShaderEffectSource { id: ftex; sourceItem: fblur; hideSource: true; live: true; visible: false; width: fh.width; height: fh.height }
        }
    }
    signal guides(bool gx, bool gy)
    signal dropped(rect r)                 // widget solto (retangulo final): a camada pisca as linhas de alinhamento
    // fim do arrasto em grupo: todos os selecionados ganham a mesma mudanca (uma gravacao so)
    function commitGroup(dx, dy) {
        const a = area, ps = []
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i)
            if (!it || !DeskState.inSel(it.wid)) continue
            ps.push({ id: it.wid, fx: Math.max(0, Math.min(1, (it.bx + dx - a.x) / Math.max(1, a.width - it.width))), fy: Math.max(0, Math.min(1, (it.by + dy - a.y) / Math.max(1, a.height - it.height))) })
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
            readonly property string cardStyle: { const c = w ? DeskState.opt(w, "card") : "auto"; return c === "auto" ? Settings.desktopCardStyle : c }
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
            readonly property real bx: docked ? view.area.x : view.area.x + pos.fx * Math.max(0, view.area.width - tw)
            readonly property real by: docked ? view.area.y + view.area.height - th : view.area.y + pos.fy * Math.max(0, view.area.height - th)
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
            // tom (opcao "Cor"): global = o padrao da pagina Widgets; auto = claro/escuro pelo brilho do wallpaper embaixo;
            // primary/secondary/tertiary = uma familia da paleta (cartao no tom suave, texto e destaques na cor); neutral = so o
            // texto do tema; custom = a cor escolhida. Cada widget recebe fg, dim, ac (destaque), ac2 (cor companheira, ex.:
            // ponteiro dos minutos), cont (versao suave, ex.: a flor) e contInk (texto/marcas em cima da versao suave).
            readonly property real lum: { const a = DeskState.auto[wid]; return a && a.lum !== undefined ? a.lum : 0.3 }
            // wall0..wall7: uma cor de verdade do wallpaper (acompanha a troca de wallpaper), tratada como "minha cor"
            readonly property string rawTone: { const t = w ? DeskState.opt(w, "tone") : "global"; return t === "global" ? Settings.desktopTone : t }
            readonly property bool wallTone: rawTone.indexOf("wall") === 0
            readonly property string tone: wallTone ? "custom" : rawTone
            readonly property color custom: wallTone ? Theme.readable(ThemeColors.wallColor(parseInt(rawTone.slice(4)) || 0))
                : tone === "custom" ? (w && w.opts && w.opts.fgColor ? w.opts.fgColor : Settings.desktopToneColor) : "white"
            readonly property bool fam: tone === "primary" || tone === "secondary" || tone === "tertiary"
            readonly property var pal: Theme.family(fam ? tone : "primary")
            readonly property bool bare: cardStyle === "none"
            readonly property bool frosted: cardStyle === "frost" && view.frostOk && !!view.frostTex
            readonly property bool glassy: cardStyle === "glass" || (cardStyle === "frost" && !frosted)   // fosco sem wallpaper cai no vidro
            readonly property bool light: lum > 0.62 && !view.darkBg   // wallpaper claro embaixo: texto escuro
            readonly property color ink: light ? "#16151b" : "#f6f3fa"
            // sobre wallpaper claro (sem fundo) as cores da paleta escurecem para continuar legiveis
            function wallSafe(c) { return bare && light ? Qt.darker(c, 1.9) : c }
            // cartao com cor escolhida (Composicao): o texto usa o "sobre" dessa cor (tom global/neutro)
            readonly property color roleInk: Theme.role(({ primary: "onPrimary", primaryContainer: "onPrimaryContainer", secondaryContainer: "onSecondaryContainer", tertiaryContainer: "onTertiaryContainer" })[cardRole] ?? "text")
            readonly property color fgT: roleCard && !fam && tone !== "custom" ? roleInk
                : tone === "custom" ? custom
                : fam ? (bare ? (light ? Qt.darker(pal.main, 2.4) : pal.contInk) : pal.contInk)
                : tone === "neutral" ? (bare ? ink : Theme.text)
                : bare ? ink : Theme.text
            readonly property color acT: roleCard && !fam && tone !== "custom" ? (cardRole === "primary" ? roleInk : cardRole === "secondaryContainer" ? Theme.secondary : cardRole === "tertiaryContainer" ? Theme.tertiary : Theme.accent)
                : tone === "custom" ? custom
                : tone === "neutral" ? fgT
                : fam ? wallSafe(pal.main)
                : bare ? (light ? Qt.darker(Theme.accent, 1.8) : Qt.lighter(Theme.accent, 1.1)) : Theme.accent
            readonly property color ac2T: tone === "custom" ? Qt.tint(custom, Qt.rgba(0, 0, 0, 0.25)) : tone === "neutral" ? Qt.rgba(fgT.r, fgT.g, fgT.b, 0.7) : wallSafe(pal.pair)
            readonly property color contT: tone === "custom" ? Qt.tint(Theme.bg, Qt.rgba(custom.r, custom.g, custom.b, 0.35))
                : tone === "neutral" ? Theme.card : (bare && light ? Qt.lighter(pal.cont, 1.6) : pal.cont)
            readonly property color contInkT: tone === "custom" ? Qt.lighter(custom, 1.25) : tone === "neutral" ? Theme.text : (bare && light ? Qt.darker(pal.main, 2.2) : pal.contInk)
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
            // fundo do cartao: no tom escolhido usa a versao suave da familia
            readonly property string cardRole: w ? DeskState.opt(w, "cardRole") : "auto"
            readonly property bool roleCard: cardRole !== "auto" && cardRole !== undefined && !bare
            readonly property color cardBase: roleCard ? Theme.role(cardRole) : fam ? pal.cont : tone === "custom" ? contT : Theme.bg
            readonly property real alphaOpt: w ? Number(DeskState.opt(w, "cardAlpha")) || 0 : 0
            readonly property real cardA: alphaOpt > 0 ? alphaOpt / 100 : Settings.desktopCard / 100
            readonly property real scrimA: w ? (Number(DeskState.opt(w, "scrim")) || 0) / 100 : 0
            readonly property string radiusOpt: w ? String(DeskState.opt(w, "radius")) : "auto"
            readonly property real cardR: radiusOpt === "pill" ? Math.min(width, height) / 2 : radiusOpt !== "auto" && Number(radiusOpt) > 0 ? Math.min(Number(radiusOpt), Math.min(width, height) / 2) : Math.min(30, Math.min(width, height) * 0.2)
            // opcoes de composicao que o conteudo recebe (caixas internas, selos, destaque)
            readonly property string accRole: w ? DeskState.opt(w, "accentRole") : "auto"
            readonly property var compo: ({
                innerRole: w ? DeskState.opt(w, "innerRole") : "auto", innerAlpha: w ? (Number(DeskState.opt(w, "innerAlpha")) || 0) / 100 : 0,
                innerRadius: w ? Number(DeskState.opt(w, "innerRadius")) || 0 : 0, badgeShape: w ? DeskState.opt(w, "badgeShape") : "auto",
                accentRole: accRole, accent: accRole === "auto" || accRole === "mix" ? ac : Theme.role(accRole), third: pal.third,
                cardBase: Qt.rgba(cardBase.r, cardBase.g, cardBase.b, 1), radius: cardR, scrim: scrimA })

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
            Rectangle {
                id: bg
                anchors.fill: parent
                radius: card.cardR
                color: card.cardStyle === "card" ? Qt.rgba(card.cardBase.r, card.cardBase.g, card.cardBase.b, card.cardA)
                    : card.glassy ? Qt.rgba(card.cardBase.r, card.cardBase.g, card.cardBase.b, Math.max(0.32, card.cardA * 0.55))
                    : "transparent"
                border.width: card.bare ? 0 : 1
                border.color: card.glassy ? Qt.rgba(1, 1, 1, 0.14) : card.frosted ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6)
                clip: !card.bare
                Behavior on radius { MotionAnim { use: "desktop" } }
                Behavior on color { enabled: targetProperty.object?.visible ?? false; ColorAnimation { duration: 220 } }
                // vidro como lente: bruma, brilho diagonal e aro de luz (so estatico, so no estilo vidro)
                // fosco: a regiao do cartao na textura compartilhada, tingida com a cor do cartao (um ShaderEffect pequeno, sem camada propria)
                ShaderEffect {
                    anchors.fill: parent
                    visible: card.frosted
                    property var source: card.frosted ? view.frostTex : null
                    property vector4d region: Qt.vector4d(card.x / Math.max(1, view.width), card.y / Math.max(1, view.height), card.width / Math.max(1, view.width), card.height / Math.max(1, view.height))
                    property color tint: Qt.rgba(card.cardBase.r, card.cardBase.g, card.cardBase.b, Math.max(0.28, card.cardA * 0.8))
                    property vector2d size: Qt.vector2d(width, height)
                    property real radius: bg.radius
                    fragmentShader: Qt.resolvedUrl("shaders/frost.frag.qsb")
                }
                Loader {
                    anchors.fill: parent
                    active: card.glassy
                    sourceComponent: Item {
                        Rectangle { anchors.fill: parent; radius: bg.radius
                            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10) } GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.02) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.06) } } }
                        Rectangle { x: parent.width * 0.08; y: 1; width: parent.width * 0.84; height: Math.min(parent.height * 0.4, 40); radius: height / 2
                            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.16) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) } } }
                        Rectangle { anchors.fill: parent; radius: bg.radius; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)
                            Rectangle { anchors.fill: parent; anchors.margins: 1; radius: parent.radius - 1; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.05) } }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: bg.radius
                    visible: card.scrimA > 0 && !card.bare
                    color: Qt.rgba(0, 0, 0, card.scrimA)
                }
                Loader {
                    id: content
                    anchors.fill: parent
                    anchors.margins: content.item && content.item.pad !== undefined && content.item.pad >= 0 ? content.item.pad : card.bare ? 4 : 18
                    sourceComponent: DeskWidgets.component(card.w ? card.w.type : "")
                    asynchronous: true   // varios widgets novos (preset, inicio) entram em quadros seguidos em vez de travar
                    onLoaded: card.feed()
                    // sem fundo: sombra suave para ler em cima de qualquer wallpaper
                    // (menos nos que tem fundo proprio, como o relogio flor: a sombra virava uma copia da forma por baixo)
                    layer.enabled: card.bare && Settings.desktopShadow && !(content.item && content.item.ownBackground)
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
                const l = Settings.desktopWidgets || []
                if (l.length && l[l.length - 1].id !== wid) DeskState.bringToFront(wid)   // traz para a frente ao pressionar
                if (DeskState.editing && !ctrl && !DeskState.inSel(wid)) DeskState.selection = [wid]
                card.moving = true; DeskState.dragging = wid; DeskState.gdx = 0; DeskState.gdy = 0
            }
            function dragMove(dx, dy) {
                if (!card.moving) return
                if (Math.abs(dx) + Math.abs(dy) > 4) didDrag = true
                const a = view.area
                let nx = Math.max(a.x, Math.min(a.x + a.width - card.width, card.bx + dx))
                let ny = Math.max(a.y, Math.min(a.y + a.height - card.height, card.by + dy))
                if (Settings.desktopSnap) { nx = a.x + Math.round((nx - a.x) / 24) * 24; ny = a.y + Math.round((ny - a.y) / 24) * 24 }
                const cxs = a.x + (a.width - card.width) / 2, cys = a.y + (a.height - card.height) / 2
                const gx = Math.abs(nx - cxs) < 18, gy = Math.abs(ny - cys) < 18
                if (gx) nx = cxs
                if (gy) ny = cys
                view.guides(gx, gy)
                card.ox = nx - card.bx; card.oy = ny - card.by
                DeskState.gdx = card.ox; DeskState.gdy = card.oy
            }
            function dragEnd() {
                if (!card.moving) return
                if (didDrag) {
                    const a = view.area
                    view.dropped(Qt.rect(card.bx + card.ox, card.by + card.oy, card.width, card.height))
                    if (DeskState.editing && DeskState.selection.length > 1 && DeskState.inSel(card.wid)) view.commitGroup(card.ox, card.oy)
                    else {
                        const fx = Math.max(0, Math.min(1, (card.bx + card.ox - a.x) / Math.max(1, a.width - card.width)))
                        const fy = Math.max(0, Math.min(1, (card.by + card.oy - a.y) / Math.max(1, a.height - card.height)))
                        DeskState.setPos(card.wid, fx, fy)
                    }
                }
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
                                const nx = Math.max(a.x, Math.min(x0, a.x + a.width - nw)), ny = Math.max(a.y, Math.min(y0, a.y + a.height - nh))
                                DeskState.setGeom(card.wid, card.pvC, card.pvR, Math.max(0, Math.min(1, (nx - a.x) / Math.max(1, a.width - nw))), Math.max(0, Math.min(1, (ny - a.y) / Math.max(1, a.height - nh))))
                            }
                            card.pvC = 0; card.pvR = 0
                            return
                        }
                        const a = view.area, c = cellsW(card.dw), r = cellsH(card.dh)
                        const fx = Math.max(0, Math.min(1, (x0 - a.x) / Math.max(1, a.width - card.dw)))
                        const fy = Math.max(0, Math.min(1, (y0 - a.y) / Math.max(1, a.height - card.dh)))
                        DeskState.setGeom(card.wid, Math.round(c * 100) / 100, Math.round(r * 100) / 100, fx, fy)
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
