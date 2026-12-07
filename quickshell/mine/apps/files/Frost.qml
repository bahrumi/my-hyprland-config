// Painel de vidro fosco (previa do estilo do print): degrade claro e translucido, brilho de cima, borda de luz de 1 px
// em volta toda, um reflexo virado para a luz da janela e sombra macia (shaders/pane.frag, um quad so). A sombra sai para fora sem mudar o tamanho do item.
// Com Theme.liquid desenha o Liquid Glass (LiquidGlass.qml) no lugar: lens/prominent/liquidRadius/liquidShadow/liquidFill so valem nele.
import QtQuick

Item {
    id: pn
    property real radius: Theme.frostR
    property real shadow: 0
    property real sheen: 1
    property real spark: 0.85
    property bool lens: true                   // Liquid Glass: refrata o conteudo de tras (false: so clareia e acende o aro)
    property bool prominent: false             // Liquid Glass: vidro do item escolhido, um pouco mais denso
    property real liquidRadius: -1             // Liquid Glass: raio proprio (-1 = o mesmo de `radius`); capsulas pedem height / 2
    property real liquidShadow: -1             // Liquid Glass: sombra propria (-1 = a mesma de `shadow`)
    property var liquidFill: null              // Liquid Glass: cor do vidro (null = a do preset)
    // a luz fica acima da janela, um pouco a esquerda do centro: cada vidro reflete no ponto da borda virado para ela
    property vector2d lamp: Qt.vector2d(0, -400)
    function aim(): void {
        const w = Window.window
        if (!w || Theme.liquid) return
        const o = mapToItem(null, 0, 0)
        lamp = Qt.vector2d(w.width * 0.38 - o.x, -w.height * 0.45 - o.y)
    }
    onXChanged: Qt.callLater(aim)
    onYChanged: Qt.callLater(aim)
    onWidthChanged: Qt.callLater(aim)
    onHeightChanged: Qt.callLater(aim)
    Component.onCompleted: Qt.callLater(aim)
    Connections { target: pn.Window.window; function onWidthChanged() { Qt.callLater(pn.aim) } function onHeightChanged() { Qt.callLater(pn.aim) } }
    property color upper: Theme.paneTop
    property color lower: Theme.paneBot
    property color rimHi: Theme.rimHi
    property color rimLo: Theme.rimLo
    // o Qt entrega as cores ao shader pre-multiplicadas e o shader multiplicava de novo (o branco virava cinza: um veu escuro
    // no modo claro). No claro a cor vai como e; no escuro, escurecida do mesmo jeito: o visual escuro foi ajustado assim e fica igual
    function dk(c: color): color { return Theme.light ? c : Qt.rgba(c.r * c.a, c.g * c.a, c.b * c.a, c.a) }
    Loader {
        anchors.fill: parent
        active: Theme.liquid
        sourceComponent: LiquidGlass {
            radius: pn.liquidRadius >= 0 ? pn.liquidRadius : pn.radius
            shadow: pn.liquidShadow >= 0 ? pn.liquidShadow : pn.shadow
            lens: pn.lens
            prominent: pn.prominent
            fillOverride: pn.liquidFill
        }
    }
    ShaderEffect {
        visible: !Theme.liquid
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
        readonly property color fillTop: pn.dk(pn.upper)
        readonly property color fillBot: pn.dk(pn.lower)
        readonly property color rimHi: pn.dk(pn.rimHi)
        readonly property color rimLo: pn.dk(pn.rimLo)
        fragmentShader: Qt.resolvedUrl("shaders/pane.frag.qsb")
    }
}
