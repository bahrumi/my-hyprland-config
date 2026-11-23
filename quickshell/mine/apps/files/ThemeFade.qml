// Copia do ThemeFade.qml do shell para o Arquivos (outro processo); so a duracao vem do Theme daqui.
// Coordena a troca de tema sem tranco: cada janela registrada (FadeLayer.qml) congela a foto do que mostra, as cores mudam de
// uma vez (um so recalculo, como antes) e cada foto se funde nas cores novas na GPU. Janela escondida ou sem quadro a tempo
// (coberta, fora da tela) so troca direto. Parado: nenhum custo (so a lista de janelas).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root
    property var layers: []
    function add(l) { layers = layers.concat([l]) }
    function remove(l) { layers = layers.filter(x => x !== l) }

    readonly property int duration: Theme.dur(420)
    property var pend: null    // a troca esperando as fotos (uma mais nova substitui)
    property var held: []
    property int waiting: 0

    function run(fn) {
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
