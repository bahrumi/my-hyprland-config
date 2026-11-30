// Barrinhas do visualizador da barra desenhadas na GPU (shaders/spectrum.frag): um no so, com geometria fixa; um quadro novo
// do cava so troca uniforms (antes eram ate 32 retangulos mudando de tamanho, e o lote da barra subia de novo para a GPU).
import QtQuick

ShaderEffect {
    property var levels: []            // niveis inteiros 0..16 (1 px cada)
    property int count: 10
    property bool vertical: false
    property color ink: "white"
    readonly property vector2d res: Qt.vector2d(width, height)
    readonly property real vert: vertical ? 1 : 0
    readonly property real cnt: count   // int nao vira float no uniform (chegava ~0 e nada era desenhado)
    function pack(k) { const l = levels; return Qt.vector4d(l[k] ?? 0, l[k + 1] ?? 0, l[k + 2] ?? 0, l[k + 3] ?? 0) }
    readonly property vector4d l0: pack(0)
    readonly property vector4d l1: pack(4)
    readonly property vector4d l2: pack(8)
    readonly property vector4d l3: pack(12)
    readonly property vector4d l4: pack(16)
    readonly property vector4d l5: pack(20)
    readonly property vector4d l6: pack(24)
    readonly property vector4d l7: pack(28)
    fragmentShader: Qt.resolvedUrl("../shaders/spectrum.frag.qsb")
}
