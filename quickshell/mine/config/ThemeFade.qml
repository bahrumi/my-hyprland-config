// Coordena a troca de tema sem tranco: cada janela registrada (FadeLayer.qml) congela a foto do que mostra, as cores mudam de
// uma vez (um so recalculo, como antes) e cada foto se funde nas cores novas na GPU. Janela escondida ou sem quadro a tempo
// (coberta, fora da tela) so troca direto. Parado: nenhum custo (so a lista de janelas).
pragma Singleton

import Quickshell
import QtQuick
import qs.bar

Singleton {
    id: root
    property var layers: []
    function add(l) { layers = layers.concat([l]) }
    function remove(l) { layers = layers.filter(x => x !== l) }

    readonly property int duration: Math.round(420 / Motion.speed)
    property var pend: null    // a troca esperando as fotos (uma mais nova substitui)
    property var held: []
    property int waiting: 0

    // so fotografa com a moldura parada: com um painel ainda fechando (o seletor encolhendo depois de escolher o wallpaper),
    // a foto congelava o meio do movimento e a fusao trocava o encolher por um esmaecer. Espera parar (ate 2,5 s; depois
    // troca direto) e, se algo comecar a se mexer no meio da fusao, termina na hora
    property bool frameMoving: false   // shell.qml: o vidro elastico da moldura ainda balancando
    readonly property bool still: !frameMoving && !BarState.pickerGlide.running && !BarState.launcherGlide.running && !BarState.homeGlide.running
        && !BarState.leftGlide.running && !BarState.notifGlide.running && !BarState.osdGlide.running && !settleT.running
    property var later: null
    // aplicar um visual mexe barras e widgets (posicao, tamanho, estilo) e as cores na mesma hora: fotografar no meio disso
    // trocava o movimento deles por um esmaecer. Looks.applyData chama settle(): a fusao espera o rearranjo acabar
    function settle() { settleT.restart() }
    Timer { id: settleT; interval: Math.round(900 / Motion.speed) }
    onStillChanged: {
        if (still && later) { const f = later; later = null; stillT.stop(); run(f) }
        else if (!still) layers.forEach(l => { if (l.busy) l.finish() })
    }
    Timer { id: stillT; interval: 2500; onTriggered: { const f = root.later; root.later = null; if (f) f() } }

    // com um painel aberto o usuario esta mexendo nele: a foto congelava o painel ate a fusao acabar (trocar o wallpaper,
    // reabrir o seletor e ve-lo parado e depois "descongelar" num esmaecer). Com um deles aberto as cores trocam direto
    readonly property bool interacting: Settings.wpPickerOpen || Settings.launcherOpen || Settings.homeOpen || Settings.leftOpen
    onInteractingChanged: if (interacting) layers.forEach(l => { if (l.busy) l.finish() })
    function run(fn) {
        if (interacting) { later = null; stillT.stop(); fn(); return }
        if (!still) { later = fn; stillT.restart(); return }
        if (pend) { pend = fn; return }
        const ls = layers.filter(l => l.canFade && !l.busy)
        if (!ls.length) { fn(); return }
        pend = fn; held = []; waiting = ls.length
        guard.restart()
        ls.forEach(l => { l.duration = root.duration; l.hold(ok => root.snapped(l, ok)) })
    }
    function snapped(l, ok) {
        if (!pend) return
        if (ok) held = held.concat([l])
        if (--waiting <= 0) Qt.callLater(go)
    }
    function go() {
        guard.stop()
        const f = pend, h = held
        pend = null; held = []
        if (!f) return
        layers.forEach(l => { if (l.phase === 1 && h.indexOf(l) < 0) l.cancel() })   // foto que nao chegou a tempo
        f()
        if (!h.length) return
        // todas comecam juntas, depois que cada janela mostrou o quadro pesado da troca (a moldura demora mais que as
        // barras: comecando pela primeira pronta, a moldura pulava ~0,5 da fusao quando enfim desenhava)
        let left = h.length
        h.forEach(l => l.afterFrames(2, () => { if (--left === 0) h.forEach(x => x.release()) }))
    }
    Timer { id: guard; interval: 250; onTriggered: root.go() }
}
