// Texto do shell: Text com a fonte escolhida em Aparencia > Fontes (Theme.font). Quem define font.family continua mandando.
// Espacamento entre letras pelo tamanho (as "dynamic metrics" da Inter, como a Apple faz com a SF): texto grande fica mais
// junto, texto pequeno quase neutro. Calculado quando a fonte muda (um binding em font.letterSpacing lendo font.pixelSize
// entrava em laco onde o tamanho depende da largura). Quem define font.letterSpacing continua mandando.
import QtQuick
import qs.config

Text {
    id: t
    font.family: Theme.font
    property real autoTrack: 0
    function track() {
        const px = font.pixelSize
        const v = px > 0 ? Math.round(px * (-0.0223 + 0.185 * Math.exp(-0.1745 * px)) * 100) / 100 : 0
        if (Math.abs(font.letterSpacing - autoTrack) < 0.005 && Math.abs(v - autoTrack) >= 0.005) { autoTrack = v; font.letterSpacing = v }
    }
    onFontChanged: track()
    Component.onCompleted: track()
}
