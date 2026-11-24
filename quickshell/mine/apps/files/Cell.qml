// Item da grade: icone (ou miniatura) e nome. Sem MouseArea (o Browser trata o mouse por cima da vista).
// Selecionado: fundo suave no icone e o nome numa pilula na cor de destaque (Finder).
import QtQuick
import "util.js" as U

Item {
    id: c
    required property var model
    required property int index
    property Item br
    width: GridView.view.cellWidth
    height: GridView.view.cellHeight
    readonly property string path: model.filePath
    readonly property string name: model.fileName
    readonly property bool chosen: { br.selRev; return br.sel[path] !== undefined }
    readonly property bool hot: br.hoverIdx === index || br.dropIdx === index
    readonly property bool cur: GridView.isCurrentItem && br.activeFocus && br.kbd
    readonly property int isz: Prefs.icon
    readonly property real mt: U.ms(model.fileModified)
    readonly property string kind: model.fileIsDir ? "" : Mime.kind(name, path)
    readonly property bool canThumb: !model.fileIsDir && Mime.thumbable(name)
    readonly property int tsz: isz <= 128 ? 256 : 512
    readonly property string thumbSrc: kind === "svg" ? Places.toUri(path) : !canThumb ? "" : (Helper.thumbRev, Helper.thumb(path, tsz, mt) ?? "")
    Component.onCompleted: if (canThumb) Helper.want(path, tsz, mt)
    Component.onDestruction: if (canThumb) Helper.unwant(path, tsz, mt)

    Rectangle {
        id: plate
        x: Math.round((parent.width - width) / 2)   // inteiro: o icone dentro cai no pixel exato
        y: 4
        width: c.isz + 16
        height: c.isz + 12
        radius: 14
        color: c.chosen ? Qt.rgba(1, 1, 1, Theme.light ? 0.4 : 0.11) : c.hot ? Theme.hover : "transparent"
        border.width: c.cur || br.dropIdx === c.index ? 1.5 : c.chosen ? 1 : 0
        border.color: c.cur || br.dropIdx === c.index ? Theme.tint(0.7) : Qt.rgba(1, 1, 1, 0.26)
    }
    FileIcon {
        anchors.centerIn: plate
        size: c.isz
        name: c.name
        path: c.path
        dir: c.model.fileIsDir
        thumb: c.thumbSrc
        tint: c.model.fileIsDir ? (br.colors[c.path] ?? "") : ""
    }
    Rectangle {
        anchors.centerIn: label
        width: Math.min(c.width - 8, label.contentWidth + 12)
        height: label.contentHeight + 4
        radius: 6
        color: Theme.accent
        visible: c.chosen
    }
    Txt {
        id: label
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: plate.bottom
        anchors.topMargin: 6
        width: c.width - 16
        text: c.name
        font.pixelSize: 12
        color: c.chosen ? Theme.accentText : Theme.text
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: c.chosen ? 3 : 2
        elide: Text.ElideRight
        opacity: c.name.startsWith(".") && !c.chosen ? 0.7 : 1
    }
}
