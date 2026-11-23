// Texto do app: a fonte do shell, com o espacamento entre letras pelo tamanho (o mesmo calculo do UiText do shell).
import QtQuick

Text {
    font.family: Theme.font
    font.pixelSize: 13
    color: Theme.text
    property real autoTrack: 0
    function track() {
        const px = font.pixelSize
        const v = px > 0 ? Math.round(px * (-0.0223 + 0.185 * Math.exp(-0.1745 * px)) * 100) / 100 : 0
        if (Math.abs(font.letterSpacing - autoTrack) < 0.005 && Math.abs(v - autoTrack) >= 0.005) { autoTrack = v; font.letterSpacing = v }
    }
    onFontChanged: track()
    Component.onCompleted: track()
}
