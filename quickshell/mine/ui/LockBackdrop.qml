// Fundo da tela de bloqueio e do menu de energia: wallpaper desfocado que entra focando para desfocado (com um leve recuo),
// escurecido (Settings.lockDim) e com vinheta (o texto fica legivel em qualquer wallpaper). Mesmo desfoque nos dois (Settings.lock*).
//   progress: entrada 0..1 (o fundo aparece e desfoca); leave: saida 0..1 (volta a ficar nitido enquanto some)
//   basis: tamanho de referencia da imagem (a janela do menu de energia vive em 1x1 fechada: la vem da tela)
import QtQuick
import QtQuick.Effects
import qs.config
import qs.wallpaper

Item {
    id: bd
    property real progress: 0
    property real leave: 0
    property size basis: Qt.size(width, height)
    property bool asyncLoad: false

    Image {
        id: wp
        anchors.fill: parent
        source: Settings.lockWallpaper !== "" ? Wallpaper.stillUrl(Settings.lockWallpaper) : (Wallpaper.current !== "" ? Wallpaper.stillUrl(Wallpaper.current) : "")
        sourceSize: Qt.size(Math.round(bd.basis.width / 4), Math.round(bd.basis.height / 4))   // menor = desfoque mais forte e mais barato
        fillMode: Image.PreserveAspectCrop
        asynchronous: bd.asyncLoad
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wp
        autoPaddingEnabled: false
        blurEnabled: Settings.lockBlur > 0
        blurMax: 64
        blur: Settings.lockBlur / 100 * (0.25 + 0.75 * Math.min(1, bd.progress)) * (1 - 0.6 * bd.leave)
        scale: 1.06 - 0.06 * Math.min(1, bd.progress) + 0.04 * bd.leave
        opacity: bd.progress
    }
    Rectangle { anchors.fill: parent; color: "black"; opacity: Settings.lockDim / 100 * Math.min(1, bd.progress) }
    Rectangle {
        anchors.fill: parent
        opacity: Math.min(1, bd.progress)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.22) }
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 0.6; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.5) }
        }
    }
}
