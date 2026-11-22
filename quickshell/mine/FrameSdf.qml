// Moldura desenhada na GPU (shaders/frame.frag): recebe as caixas que o Geometry.compute calcula e une tudo
// com uma mistura suave. Sem triangulacao na CPU nem camada com multisample a cada quadro da animacao.
// Ate 8 blocos (barras, paineis, avisos); com mais, quem usa cai no desenho antigo (ver 'fits').
import QtQuick

ShaderEffect {
    id: fx
    required property var geo
    property color fill: "black"
    readonly property var bl: geo && geo.sdf ? geo.sdf.blocks : []
    readonly property bool fits: bl.length <= 8

    function bx(i) { const b = bl[i]; return b ? Qt.vector4d(b.b[0], b.b[1], b.b[2], b.b[3]) : Qt.vector4d(-9, -9, -9, -9) }
    function bp(i) { const b = bl[i]; return b ? Qt.vector4d(b.g, b.k, 0, 0) : Qt.vector4d(0, 0, 0, 0) }

    readonly property vector2d res: Qt.vector2d(width, height)
    readonly property vector4d hole: geo && geo.sdf ? Qt.vector4d(geo.sdf.hole[0], geo.sdf.hole[1], geo.sdf.hole[2], geo.sdf.hole[3]) : Qt.vector4d(0, 0, width, height)
    readonly property real holeR: geo && geo.sdf ? geo.sdf.r : 0
    readonly property int count: Math.min(8, bl.length)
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

    fragmentShader: Qt.resolvedUrl("shaders/frame.frag.qsb")
}
