// Relogio de quadro: bate uma vez por quadro da janela da moldura, no instante em que ela vai desenhar (afterAnimating: na thread
// da interface, logo antes da sincronizacao; o Qt documenta esse sinal para "sincronizar sistemas de animacao externos"), com o
// tempo preso ao compasso da tela. Motivo: com mais de uma janela visivel o Qt anima por um relogio comum de ~16 ms que escorrega
// em relacao aos 60 Hz (qsgthreadedrenderloop.cpp, startOrStopAnimationTimer: so com exatamente uma janela exposta ele anima pelo
// vsync). O shell tem ~20 janelas: todo movimento saia com micro-solucos (medido: passos de -8, -3, -9, +1, -6 px num movimento liso).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root
    property var win: null                 // QQuickWindow da moldura (shell.qml registra)
    property double now: Date.now()        // ms, sempre em multiplos do periodo enquanto os quadros vem seguidos
    readonly property real period: 1000 / 60
    signal tick()
    // pede um quadro (quem anima chama a cada passo; parado, a janela nao desenha)
    function kick() { if (win) win.update() }
    Connections {
        target: root.win
        function onAfterAnimating() {
            const t = Date.now()
            let n = root.now + root.period * Math.max(1, Math.round((t - root.now) / root.period))
            if (Math.abs(n - t) > root.period * 0.75) n = t   // estava parado (ou perdeu muitos quadros): ressincroniza
            root.now = n
            root.tick()
        }
    }
}
