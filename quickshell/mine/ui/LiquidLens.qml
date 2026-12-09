// Lente de Liquid Glass em QML, uma so para o shell: para o que o vidro do compositor (plugin minebars) nao enxerga separado, como os
// cartoes e o painel de edicao da area de trabalho, que ficam sobre o wallpaper. Le uma textura do fundo (region: o pedaco dela atras
// da lente, 0..1) e aplica a refracao da borda, o desfoque leve, a tinta e a linha de luz do preset pomme (shaders/liquidlens.frag),
// com os mesmos controles do vidro do compositor (Configuracoes > Material: Desfoque, Distorcao, Reflexo na borda) e a luz da paleta.
// Uso: LiquidLens { anchors.fill: parent; source: view.frostSharp; region: Qt.vector4d(x/W, y/H, w/W, h/H); tint: ...; radius: 18 }
import QtQuick
import qs.config

ShaderEffect {
    id: lens
    property var source: null                                // textura do fundo
    property vector4d region: Qt.vector4d(0, 0, 1, 1)        // x, y, largura, altura da lente dentro da textura (0..1)
    property color tint: "transparent"                       // cor por cima do fundo (o alfa e quanto cobre)
    property real radius: 0
    property vector2d texel: Qt.vector2d(0.0016, 0.0028)     // um texel da textura (0..1)
    readonly property vector2d size: Qt.vector2d(width, height)
    readonly property color rim: Qt.rgba(Theme.glassLight.r, Theme.glassLight.g, Theme.glassLight.b, Math.min(1, Settings.liquidRim / 100 * 2))
    // a refracao da borda na escala da lente: 100 px numa de 400 px (o vidro do compositor e proporcional ao tamanho tambem)
    readonly property real refr: Settings.liquidDistort / 100 * 100 * Math.max(0.15, Math.min(1, Math.min(width, height) / 400))
    readonly property real soft: Settings.liquidBlur / 100 * 1.6
    fragmentShader: Qt.resolvedUrl("../shaders/liquidlens.frag.qsb")
}
