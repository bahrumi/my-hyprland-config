// Vidro fosco para cartoes dentro de paineis e janelas (shaders/pane.frag, um quad so): degrade translucido, brilho de cima,
// borda de luz de 1 px em volta toda, um reflexo no ponto da borda virado para a luz da janela e sombra macia opcional.
// Ponha como primeiro filho (anchors.fill: parent) de um Rectangle transparente; a sombra sai para fora sem mudar o tamanho.
// Copia do apps/files/Frost.qml (o app Arquivos roda em outro processo, com o proprio Theme).
import QtQuick
import qs.config

Item {
    id: pn
    property real radius: 14
    property real shadow: 0
    property real sheen: 1
    property real spark: 0.85
    property color upper: Qt.rgba(1, 1, 1, Theme.lightMode ? 0.32 : 0.075)
    property color lower: Qt.rgba(1, 1, 1, Theme.lightMode ? 0.22 : 0.035)
    property color rimHi: Theme.frostRimHi
    property color rimLo: Theme.frostRimLo
    // a luz fica acima da janela, um pouco a esquerda do centro: cada vidro reflete no ponto da borda virado para ela
    property vector2d lamp: Qt.vector2d(0, -400)
    function aim(): void {
        const w = Window.window
        if (!w) return
        const o = mapToItem(null, 0, 0)
        lamp = Qt.vector2d(w.width * 0.38 - o.x, -w.height * 0.45 - o.y)
    }
    onXChanged: Qt.callLater(aim)
    onYChanged: Qt.callLater(aim)
    onWidthChanged: Qt.callLater(aim)
    onHeightChanged: Qt.callLater(aim)
    onVisibleChanged: if (visible) Qt.callLater(aim)
    Component.onCompleted: Qt.callLater(aim)
    // o Qt entrega as cores ao shader pre-multiplicadas e o shader multiplicava de novo (o branco virava cinza: um veu escuro
    // no modo claro). No claro a cor vai como e; no escuro, escurecida do mesmo jeito: o visual escuro foi ajustado assim e fica igual
    function dk(c: color): color { return Theme.lightMode ? c : Qt.rgba(c.r * c.a, c.g * c.a, c.b * c.a, c.a) }
    ShaderEffect {
        x: -pn.shadow
        y: -pn.shadow
        width: pn.width + 2 * pn.shadow
        height: pn.height + 2 * pn.shadow
        readonly property vector2d res: Qt.vector2d(width, height)
        readonly property real pad: pn.shadow
        readonly property real rad: pn.radius
        readonly property real sheen: pn.sheen
        readonly property real shadowA: pn.shadow > 0 ? 0.15 : 0
        readonly property real spark: pn.spark
        readonly property vector2d lamp: pn.lamp
        readonly property vector4d glint: Theme.glint
        readonly property real glintT: Theme.glintT
        readonly property color fillTop: pn.dk(pn.upper)
        readonly property color fillBot: pn.dk(pn.lower)
        readonly property color rimHi: pn.dk(pn.rimHi)
        readonly property color rimLo: pn.dk(pn.rimLo)
        fragmentShader: Qt.resolvedUrl("../shaders/pane.frag.qsb")
    }
}
