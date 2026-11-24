// Icone de arquivo ou pasta (Art.qml): forma tingida pelo tema + emblema; a miniatura, quando existe, toma o lugar do desenho.
// Pequeno (< 28 px, listas): arquivo com emblema vira so o glifo (como Zed/VS Code a 16 px); pasta fica sem emblema.
// Estilo "do sistema" (Art.own falso): o icone do tema instalado, sem emblema.
// Nitidez: o desenho sai rasterizado no tamanho exato (px vai dentro do SVG: o Qt ignora o sourceSize de data: URL e
// ampliava o desenho de 48 px) e quem posiciona o icone usa pixel inteiro (x/y arredondados, pixelAligned nas listas).
import QtQuick

Item {
    id: fi
    property string name
    property string path
    property bool dir: false
    property int size: 48
    property string thumb: ""
    property string tint: ""          // cor da pasta (Art.colorNames ou "h:<matiz>"); vazio = a do tema
    readonly property bool small: size < 28
    readonly property int px: Math.round(size * (Screen.devicePixelRatio || 1))   // rasteriza no tamanho de tela exato
    readonly property var em: dir ? ({ g: 0, c: Theme.muted, label: "" }) : Art.fileEmblem(name, path)
    readonly property int glyph: dir ? Art.folderEmblem(name, path) : em.g
    readonly property bool drawn: !th.visible
    width: size
    height: size
    opacity: name.startsWith(".") ? 0.6 : 1

    Image {
        id: th
        anchors.fill: parent
        source: fi.thumb
        sourceSize: Qt.size(fi.size * 2, fi.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        visible: status === Image.Ready && fi.thumb !== ""
    }
    Image {
        anchors.fill: parent
        visible: fi.drawn && !(Art.own && fi.small && !fi.dir && fi.glyph > 0)
        source: !Art.own ? (fi.dir ? Art.sysFolder(fi.name, fi.path, fi.tint) : Art.sysFile(fi.name, fi.path))
            : fi.dir ? Art.folderOf(fi.tint, fi.small, fi.px) : Art.sheetOf(fi.small, fi.px)
        sourceSize: Qt.size(fi.px, fi.px)
    }
    Text {
        visible: Art.own && fi.drawn && fi.glyph > 0 && !(fi.small && fi.dir)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.top
        anchors.verticalCenterOffset: fi.small ? fi.size / 2 : fi.size * (fi.dir ? 0.58 : 0.6)
        text: String.fromCodePoint(fi.glyph)
        font.family: Ico.family
        font.pixelSize: fi.small ? Math.round(fi.size * 0.86) : Math.round(fi.size * (fi.dir ? 0.36 : 0.42))
        color: fi.dir ? Art.inkOf(fi.tint) : fi.em.c
    }
    Text {
        visible: Art.own && fi.drawn && !fi.dir && fi.glyph === 0 && fi.em.label !== "" && fi.size >= 32
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.top
        anchors.verticalCenterOffset: fi.size * 0.63
        text: fi.em.label
        font.family: Theme.font
        font.pixelSize: Math.max(8, Math.round(fi.size * 0.16))
        font.weight: Font.Bold
        color: Theme.muted
    }
}
