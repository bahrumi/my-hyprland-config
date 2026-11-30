// Valor que desliza ate 'to' no compasso da tela (FrameClock), com a curva escolhida para o lugar 'use' (Motion; na volta a 0, a
// curva de saida). No lugar de Behavior + NumberAnimation onde o movimento precisa ser liso e casado com o vidro da moldura.
// Trocar o alvo no meio recomeca do ponto atual, como o Behavior.
import QtQuick
import qs.config
import qs.frame

QtObject {
    id: g
    property real to: 0
    property string use: "bars"
    property real value: 0
    property real from: 0
    property double t0: 0
    property var curve: null
    property bool running: false
    Component.onCompleted: value = to
    onToChanged: {
        from = value
        curve = Motion.sampler(use, to < 0.5)
        if (!curve || curve.duration <= 0) { value = to; running = false; return }
        t0 = Date.now()
        running = true
        FrameClock.kick()
    }
    property Connections conn: Connections {
        target: FrameClock
        enabled: g.running
        function onTick() {
            const u = (FrameClock.now - g.t0) / g.curve.duration, k = g.curve.sample(Math.max(0, u))
            // a mola segue a propria cauda ate faltar 0,08 % (menos de meio pixel; a curva acabava com 0,2 % faltando e o painel
            // "encaixava" ~2 px no fim; com 0,04 % o fechamento ganhava ~6 quadros mexendo menos de 1 px)
            if (u >= 1 && (Math.abs(1 - k) < 0.0008 || u > 2.5)) { g.value = g.to; g.running = false; return }
            g.value = g.from + (g.to - g.from) * k
            FrameClock.kick()
        }
    }
}
