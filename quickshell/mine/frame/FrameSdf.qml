// Moldura desenhada na GPU (shaders/frame.frag): recebe as caixas que o Geometry.compute calcula e une tudo
// com uma mistura suave. Sem triangulacao na CPU nem camada com multisample a cada quadro da animacao.
// Ate 8 blocos (barras, paineis, avisos); com mais, quem usa cai no desenho antigo (ver 'fits').
// Vidro: brilho por dentro da borda (rimA, Settings.glassRim). Elastico: cada bloco que anda se alonga na direcao em que cresce
// e incha um pouco, proporcional a velocidade, e volta numa mola ao parar (ideia da deformacao do caelestia; aqui o vidro so
// cresce, nunca fica menor que o conteudo, que tem tamanho fixo). A fisica so roda enquanto algo se mexe.
import QtQuick
import qs.bar
import qs.config

ShaderEffect {
    id: fx
    required property var geo
    property color fill: "black"
    // troca de tema: a paleta muda de uma vez; a moldura, a maior superficie, desliza ate a cor nova na GPU (so o uniform muda)
    Behavior on fill { ColorAnimation { duration: 450; easing.type: Easing.OutCubic } }
    readonly property var bl: geo && geo.sdf ? geo.sdf.blocks : []
    readonly property bool fits: bl.length <= Geometry.maxSdfBlocks
    readonly property real elastic: Settings.frameElastic / 100
    property bool publish: false   // so a moldura da tela principal conta ao BarState quanto a ponta do painel passou (px)

    // ---- fisica da deformacao (por bloco, pela chave id) ----
    // a velocidade sai de cada mudanca da geometria (no mesmo instante, sem atrasar um quadro); o relogio (FrameAnimation)
    // so integra a mola depois que a geometria para de mudar
    property var phys: ({})
    property var deformed: null
    readonly property var dbl: deformed ?? bl
    property bool moving: false
    property double lastChange: 0
    readonly property bool springEnabled: visible && elastic > 0.001
    onSpringEnabledChanged: syncGeometry()
    onBlChanged: syncGeometry()

    function syncGeometry() {
        if (!springEnabled || !bl.length) {
            moving = false
            deformed = null
            phys = ({})
            if (publish) BarState.panelTip = 0
            return
        }
        const now = clock(), current = {}
        for (const b of bl) {
            let s = phys[b.id]
            if (!s || s.side !== b.s) {
                current[b.id] = { side: b.s, d: b.vb, t: now, ti: now, x: 1, v: 0, tg: 1, vf: 0 }
                continue
            }
            current[b.id] = s
            // velocidade em janelas de pelo menos 12 ms e suavizada: os quadros chegam irregulares (27 ms e depois 4 ms no comeco da
            // abertura) e a medida crua pulava 865 -> 2176 -> 855 px/s, virando tranco no vidro e no conteudo que segue a ponta
            const dt = (now - s.t) / 1000
            if (dt < 0.012) continue
            const vel = (b.vb - s.d) / dt
            s.vf += (vel - s.vf) * 0.5
            s.tg = s.vf > 0 ? 1 + Math.min(s.vf * b.amt * elastic, 0.25) : 1   // so estica crescendo: ao recolher o vidro alongado ficava alem do conteudo (feio)
            s.d = b.vb; s.t = now
        }
        phys = current
        lastChange = now
        moving = !integrate(now)
    }
    // a moldura da tela principal integra no relogio de quadro (FrameClock: compasso da tela, junto com o progresso dos paineis);
    // as outras telas, no relogio do Qt
    function clock() { return publish ? FrameClock.now : Date.now() }
    function step() {
        const now = clock()
        if (now - fx.lastChange > 40) for (const k in fx.phys) { fx.phys[k].tg = 1; fx.phys[k].vf = 0 }   // parou de andar: a mola volta ao normal
        if (fx.integrate(now)) fx.moving = false
    }
    FrameAnimation { running: !fx.publish && fx.visible && fx.moving; onTriggered: fx.step() }
    Connections { target: FrameClock; enabled: fx.publish && fx.visible && fx.moving; function onTick() { fx.step(); if (fx.moving) FrameClock.kick() } }
    onMovingChanged: if (moving && publish) FrameClock.kick()
    function boxOf(b, sn, st) {
        // alonga a profundidade a partir da borda da tela e incha a largura em volta do centro (nunca menos que 1)
        const c = (b.lo + b.hi) / 2, hw = (b.hi - b.lo) / 2 * st
        const vb = b.det ? b.vb : b.vb * sn, va = b.va
        const W = fx.width, H = fx.height, lo = c - hw, hi = c + hw
        return b.s === "top" ? [lo, va, hi, vb] : b.s === "bottom" ? [lo, H - vb, hi, H - va] : b.s === "left" ? [va, lo, vb, hi] : [W - vb, lo, W - va, hi]
    }
    // integra a mola de cada bloco ate agora e monta as caixas; devolve true se tudo ja esta parado
    function integrate(now) {
        const p = phys
        let out = null, rest = true, ps = 0
        for (let i = 0; i < bl.length; ++i) {
            const b = bl[i]
            const s = p[b.id]
            const dt = Math.max(0, Math.min(0.05, (now - s.ti) / 1000)); s.ti = now
            // mola subamortecida com amortecimento implicito (estavel mesmo com quadro lento): k 200, c 16 como no caelestia
            s.v = (s.v - 200 * (s.x - s.tg) * dt) / (1 + 16 * dt)
            s.x += s.v * dt
            if (Math.abs(s.x - 1) > 0.001 || Math.abs(s.v) > 0.02 || s.tg > 1.001) rest = false
            // gelatina (como o caelestia): acima de 1 o vidro alonga; quando a mola volta abaixo de 1, em vez de encolher (o
            // conteudo vazaria) ele alarga. Alterna alongar/alargar ate assentar, sem nunca ficar menor que o conteudo
            const sn = Math.max(1, s.x), st = s.x >= 1 ? 1 + (s.x - 1) * 0.25 : 1 + (1 - s.x) * 0.8
            if (b.panel) ps = Math.max(ps, b.vb * (sn - 1))
            if (sn > 1.0005 || st > 1.0005) {
                if (!out) out = bl.slice()
                out[i] = { b: boxOf(b, sn, st), g: b.g, k: b.k }
            }
        }
        deformed = rest ? null : out
        if (publish && rest) BarState.panelTip = 0
        else if (publish && Math.abs(BarState.panelTip - ps) > 0.05) BarState.panelTip = ps
        return rest
    }

    function bx(i) { const b = dbl[i]; return b ? Qt.vector4d(b.b[0], b.b[1], b.b[2], b.b[3]) : Qt.vector4d(-9, -9, -9, -9) }
    function bp(i) { const b = dbl[i]; return b ? Qt.vector4d(b.g, b.k, 0, 0) : Qt.vector4d(0, 0, 0, 0) }

    readonly property vector2d res: Qt.vector2d(width, height)
    readonly property vector4d hole: geo && geo.sdf ? Qt.vector4d(geo.sdf.hole[0], geo.sdf.hole[1], geo.sdf.hole[2], geo.sdf.hole[3]) : Qt.vector4d(0, 0, width, height)
    readonly property real holeR: geo && geo.sdf ? geo.sdf.r : 0
    readonly property int count: Math.min(Geometry.maxSdfBlocks, dbl.length)
    readonly property real rimA: Settings.glass ? Settings.glassRim / 100 : Settings.glassRim / 250
    readonly property color rimCol: Theme.frostRim
    readonly property vector4d glint: Theme.glint
    readonly property real glintT: Theme.glintT
    readonly property real frostK: Settings.glass ? 0.08 : 0   // vidro fosco: preenchimento um pouco leitoso
    readonly property vector4d b0: bx(0)
    readonly property vector4d b1: bx(1)
    readonly property vector4d b2: bx(2)
    readonly property vector4d b3: bx(3)
    readonly property vector4d b4: bx(4)
    readonly property vector4d b5: bx(5)
    readonly property vector4d b6: bx(6)
    readonly property vector4d b7: bx(7)
    readonly property vector4d p0: bp(0)
    readonly property vector4d p1: bp(1)
    readonly property vector4d p2: bp(2)
    readonly property vector4d p3: bp(3)
    readonly property vector4d p4: bp(4)
    readonly property vector4d p5: bp(5)
    readonly property vector4d p6: bp(6)
    readonly property vector4d p7: bp(7)

    // Quatro faixas cobrem a moldura. No centro garantidamente transparente nem roda o fragment shader.
    mesh: Qt.size(1, 4)
    readonly property vector4d clearBox: {
        // O halo vai ate 20 px com gradiente limitado a 2. Dois px extras protegem as derivadas na borda.
        const margin = holeR + 42
        let l = hole.x + margin, t = hole.y + margin
        let r = hole.z - margin, b = hole.w - margin
        for (let i = 0; i < count; ++i) {
            const block = dbl[i], original = bl[i]
            if (!block || !original) return Qt.vector4d(width / 2, height / 2, width / 2, height / 2)
            const box = block.b, pad = block.k + 42
            switch (original.s) {
            case "left":   l = Math.max(l, box[2] + pad); break
            case "right":  r = Math.min(r, box[0] - pad); break
            case "top":    t = Math.max(t, box[3] + pad); break
            case "bottom": b = Math.min(b, box[1] - pad); break
            }
        }
        if (l >= r || t >= b) return Qt.vector4d(width / 2, height / 2, width / 2, height / 2)
        return Qt.vector4d(l, t, r, b)
    }
    vertexShader: Qt.resolvedUrl("../shaders/frame.vert.qsb")
    fragmentShader: Qt.resolvedUrl("../shaders/frame.frag.qsb")
}
