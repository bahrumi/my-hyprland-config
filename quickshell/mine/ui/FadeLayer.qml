// Troca de tema sem tranco, por janela (o shell coordena pelo ThemeFade.qml): congela uma foto do conteudo, as cores novas
// entram por baixo e a foto se funde nelas na GPU (shaders/themefade.frag). Animar a paleta custava ~35 ms de JS por passo;
// assim as cores trocam uma vez so e o resto e textura. Parado, nao existe nada ativo: nem camada, nem foto, nem conexao.
// Uso: FadeLayer { target: janela.contentItem } dentro da janela (registra-se sozinho no ThemeFade). Copia em
// apps/files/FadeLayer.qml (o Arquivos e outro processo, sem os singletons do shell): la o Theme.qml chama hold/afterFrames/release.
// A foto e um ShaderEffectSource congelado (live: false) dentro do efeito: o contentItem das janelas do Quickshell nasce no
// C++ e o grabToImage recusa ("item has no QML engine").
import QtQuick
import qs.config

Item {
    id: fl
    required property Item target
    property int duration: 420
    property url shader: Qt.resolvedUrl("../shaders/themefade.frag.qsb")
    readonly property var win: target ? target.Window.window : null
    readonly property bool canFade: !!win && win.visible && target.width > 1 && target.height > 1
    property int phase: 0      // 0 parado, 1 foto (a janela ja passa pelo efeito, k = 0), 2 fundindo
    readonly property bool busy: phase !== 0
    property real k: 0
    property var ready: null
    property var after: null
    property int frames: 0
    Component.onCompleted: ThemeFade.add(fl)
    Component.onDestruction: { finish(); ThemeFade.remove(fl) }

    // 1) a janela passa a ser desenhada pelo efeito com a foto congelada e k = 0 (igual ao que ja estava na tela);
    //    cb(true) quando a foto existe. A troca de cores vem depois, por baixo da foto
    function hold(cb) {
        if (!canFade || phase !== 0) { cb(false); return }
        phase = 1; k = 0; ready = cb
        target.layer.effect = fx
        target.layer.enabled = true
    }
    function snapped() { if (phase !== 1 || !ready) return; const cb = ready; ready = null; cb(true) }
    // 2) funde a foto nas cores novas (quem coordena chama todas juntas, depois do quadro pesado da troca)
    function release() { if (phase !== 1) return; phase = 2; anim.restart() }
    function cancel() { finish() }
    function finish() {
        anim.stop(); waitT.stop(); after = null; ready = null
        if (target && target.layer.enabled) { target.layer.enabled = false; target.layer.effect = null }
        k = 0; phase = 0
    }
    // fn depois de n quadros desta janela: comecar a fusao antes do quadro pesado da troca faria o relogio das animacoes
    // pular ~50 ms logo no comeco. Sem quadros (janela coberta), vai assim mesmo em 150 ms
    function afterFrames(n, fn) { frames = n; after = fn; waitT.restart() }
    function fire() { const f = after; after = null; waitT.stop(); if (f) f() }
    Connections {
        target: fl.after ? fl.win : null
        function onFrameSwapped() { if (--fl.frames <= 0) fl.fire() }
    }
    Timer { id: waitT; interval: 150; onTriggered: fl.fire() }
    // nunca fica presa na foto (quem coordena sumiu no meio): volta ao vivo
    Timer { interval: 1500; running: fl.phase === 1; onTriggered: fl.finish() }
    NumberAnimation { id: anim; target: fl; property: "k"; from: 0; to: 1; duration: fl.duration; easing.type: Easing.InOutSine; onFinished: fl.finish() }

    Component {
        id: fx
        ShaderEffect {
            property var source          // a camada da janela, ao vivo (o Qt preenche: layer.samplerName)
            readonly property real k: fl.k
            readonly property Item old: oldSrc
            fragmentShader: fl.shader
            // nasce e morre com a camada: a foto nunca fica velha. Fica fora do conteudo (o efeito mora no item raiz da
            // janela), entao nao se fotografa a si mesma
            ShaderEffectSource {
                id: oldSrc
                visible: false
                sourceItem: fl.target
                live: false
                onScheduledUpdateCompleted: fl.snapped()
                Component.onCompleted: scheduleUpdate()
            }
        }
    }
}
