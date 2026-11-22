// Borda de vidro (shaders/rim.frag) para superficies flutuantes: ponha como ultimo filho de um Rectangle arredondado
// (anchors.fill: parent; radius: parent.radius). A mesma luz da moldura: faixa fina por dentro da borda, mais forte em cima.
// Superficie de conteudo (cartao dentro de painel) nao leva: o vidro e da camada que flutua (Liquid Glass, Apple).
import QtQuick

ShaderEffect {
    id: fx
    property real radius: 0
    property real strength: Settings.glassRim / 100
    property color light: Theme.rimLight
    visible: strength > 0.01 && width > 4 && height > 4
    readonly property vector2d res: Qt.vector2d(width, height)
    readonly property real rad: radius
    readonly property real rimA: strength
    readonly property color rimCol: light
    fragmentShader: Qt.resolvedUrl("shaders/rim.frag.qsb")
}
