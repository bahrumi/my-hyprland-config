// Anel ou arco de progresso desenhado na GPU (shaders/arc.frag): mudar o valor ou a cor so troca um uniform.
// O Canvas que ele substitui repintava na CPU a cada segundo (uso do processador) e em toda troca de tema.
import QtQuick

ShaderEffect {
    property real a0: -Math.PI / 2       // inicio (rad, sentido horario a partir das 3 h)
    property real span: Math.PI * 2      // abertura da trilha
    property real value: 0               // 0..1
    property real thick: 2.5             // espessura (px)
    property color track: "transparent"
    property color ink: "white"
    readonly property vector2d res: Qt.vector2d(width, height)
    fragmentShader: Qt.resolvedUrl("shaders/arc.frag.qsb")
}
