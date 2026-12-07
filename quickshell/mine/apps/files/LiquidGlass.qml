// Liquid Glass (Apple), variante regular: lente de bisel squircle que desloca o conteudo desfocado de tras pela lei de Snell,
// luminosidade clareada, aro de luz com direcao fixa e sombra macia (shaders/liquid.frag, um quad so; fisica de kube.io).
// O conteudo vem de uma textura por janela (a folha ja desfocada pelo MultiEffect), achada subindo pelos pais ate quem tem
// `liquidBlur`; sem ela (lateral, abas) o vidro so clareia e acende o aro sobre o desfoque do Hyprland.
// Nao use lente dentro do proprio item capturado (seria uma textura lendo a si mesma).
import QtQuick

Item {
    id: lg
    property real radius: 14
    property real shadow: 0
    property bool lens: true                   // procurar o conteudo de tras para refratar
    property bool prominent: false             // vidro do item escolhido: um pouco mais denso
    // a tinta do preset "pomme" do hyprglass (escuro #1a1a1a a 29%, claro branco a 42%); com conteudo atras, o fundo da folha
    property var fillOverride: null           // cor fixa escolhida por quem usa (null = a do preset)
    property color fill: fillOverride !== null ? fillOverride : source ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.6)
        : Theme.light ? Qt.rgba(1, 1, 1, prominent ? 0.6 : 0.42) : Qt.rgba(0.102, 0.102, 0.102, prominent ? 0.45 : 0.29)
    property var source: null
    property vector4d srcRect: Qt.vector4d(0, 0, 1, 1)

    function find(name: string): var {
        for (let p = parent; p; p = p.parent) if (p[name] !== undefined) return p[name]
        return null
    }
    function attach(): void { source = lens ? find("liquidBlur") : null }
    // o lugar do vidro na textura do conteudo
    function aim(): void {
        const s = source ? source.sourceItem : null
        if (s && s.width > 0 && s.height > 0) {
            const r = mapToItem(s, 0, 0, width, height)
            srcRect = Qt.vector4d(r.x / s.width, r.y / s.height, r.width / s.width, r.height / s.height)
        }
    }
    onXChanged: Qt.callLater(aim)
    onYChanged: Qt.callLater(aim)
    onWidthChanged: Qt.callLater(aim)
    onHeightChanged: Qt.callLater(aim)
    onSourceChanged: Qt.callLater(aim)
    Component.onCompleted: { attach(); Qt.callLater(aim) }
    onParentChanged: attach()
    Connections { target: lg.Window.window; function onWidthChanged() { Qt.callLater(lg.aim) } function onHeightChanged() { Qt.callLater(lg.aim) } }
    Connections {
        target: lg.source ? lg.source.sourceItem : null
        function onWidthChanged() { Qt.callLater(lg.aim) }
        function onHeightChanged() { Qt.callLater(lg.aim) }
        function onXChanged() { Qt.callLater(lg.aim) }
        function onYChanged() { Qt.callLater(lg.aim) }
    }

    ShaderEffect {
        x: -lg.shadow
        y: -lg.shadow
        width: lg.width + 2 * lg.shadow
        height: lg.height + 2 * lg.shadow
        readonly property vector2d res: Qt.vector2d(width, height)
        readonly property real pad: lg.shadow
        readonly property real rad: lg.radius
        readonly property real hasSrc: lg.source ? 1 : 0
        readonly property real shadowA: lg.shadow > 0 ? (Theme.light ? 0.10 : 0.15) : 0
        readonly property real lightUi: Theme.light ? 1 : 0
        readonly property vector4d srcRect: lg.srcRect
        readonly property color fill: lg.fill
        readonly property var blurSrc: lg.source ?? nullTex
        fragmentShader: Qt.resolvedUrl("shaders/liquid.frag.qsb")
    }
    // textura vazia para quando nao ha conteudo atras (o shader precisa de alguma)
    Item { id: nullItem; width: 1; height: 1; visible: false }
    ShaderEffectSource { id: nullTex; sourceItem: nullItem; width: 0; height: 0; visible: false }
}
