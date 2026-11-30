// Borda de vidro fosco (shaders/rim.frag) para superficies flutuantes: ponha como ultimo filho de um Rectangle arredondado
// (anchors.fill: parent; radius: parent.radius). Fio de luz em volta toda, mais forte no alto a esquerda, e um reflexo.
// Cartoes dentro de paineis usam o Frost.qml (o mesmo vidro, com preenchimento proprio).
import QtQuick
import qs.config

ShaderEffect {
    id: fx
    property real radius: 0
    property real strength: Settings.glassRim / 100
    property color light: Theme.frostRim
    visible: strength > 0.01 && width > 4 && height > 4
    readonly property vector2d res: Qt.vector2d(width, height)
    readonly property real rad: radius
    readonly property real rimA: strength
    readonly property color rimCol: light
    readonly property vector4d glint: Theme.glint
    readonly property real glintT: Theme.glintT
    // a luz fica acima da janela, um pouco a esquerda do centro (a mesma do Frost.qml): o reflexo cai no ponto da borda virado para ela
    property vector2d lamp: Qt.vector2d(0, -400)
    function aim(): void {
        const w = Window.window
        if (!w) return
        const o = mapToItem(null, 0, 0)
        lamp = Qt.vector2d(w.width * 0.38 - o.x, -w.height * 0.45 - o.y)
    }
    onWidthChanged: Qt.callLater(aim)
    onHeightChanged: Qt.callLater(aim)
    onVisibleChanged: if (visible) Qt.callLater(aim)
    Component.onCompleted: Qt.callLater(aim)
    fragmentShader: Qt.resolvedUrl("../shaders/rim.frag.qsb")
}
