// Linha da lista: icone, nome, data, tamanho e tipo (ou local, na busca e na lixeira). Sem MouseArea.
import QtQuick
import "util.js" as U

Item {
    id: c
    required property var model
    required property int index
    property Item br
    width: ListView.view.width
    height: 40
    readonly property string path: model.filePath
    readonly property string name: model.fileName
    readonly property bool dir: model.fileIsDir
    readonly property bool chosen: { br.selRev; return br.sel[path] !== undefined }
    readonly property bool hot: br.hoverIdx === index || br.dropIdx === index
    readonly property bool cur: ListView.isCurrentItem && br.activeFocus
    readonly property real mt: U.ms(model.fileModified)
    readonly property bool canThumb: !dir && Mime.thumbable(name)
    readonly property string thumbSrc: Mime.kind(name) === "svg" ? Places.toUri(path) : !canThumb ? "" : (Helper.thumbRev, Helper.thumb(path, 128, mt) ?? "")
    Component.onCompleted: if (canThumb) Helper.want(path, 128, mt)
    Component.onDestruction: if (canThumb) Helper.unwant(path, 128, mt)

    Rectangle {
        anchors { fill: parent; leftMargin: 6; rightMargin: 6; topMargin: 1; bottomMargin: 1 }
        radius: Theme.radius - 2
        color: c.chosen ? Theme.tint(0.24) : c.hot ? Theme.fill : "transparent"
        border.width: c.cur || br.dropIdx === c.index ? 1.5 : 0
        border.color: Theme.tint(0.7)
    }
    Row {
        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
        Item {
            width: parent.width - 170 - 96 - (br.wide ? 150 : 0)
            height: parent.height
            Image {
                id: thumb
                x: 0; anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                source: c.thumbSrc
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: status === Image.Ready
            }
            Image {
                x: 0; anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                visible: !thumb.visible
                source: thumb.visible ? "" : Mime.icon(c.name, c.dir, c.path)
                sourceSize: Qt.size(24, 24)
                asynchronous: true
                opacity: c.name.startsWith(".") ? 0.55 : 1
            }
            Txt {
                x: 34; width: parent.width - 40
                anchors.verticalCenter: parent.verticalCenter
                text: c.name
                elide: Text.ElideMiddle
                opacity: c.name.startsWith(".") ? 0.7 : 1
            }
        }
        Txt { width: 170; anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; text: U.date(c.model.fileModified); color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight }
        Txt { width: 96; anchors.verticalCenter: parent.verticalCenter; rightPadding: 8; horizontalAlignment: Text.AlignRight; text: c.dir ? "" : U.size(c.model.fileSize); color: Theme.muted; font.pixelSize: 12 }
        Txt {
            visible: br.wide
            width: 150; anchors.verticalCenter: parent.verticalCenter; leftPadding: 8
            text: br.mode === "trash" ? (c.model.orig ?? "").replace(Places.home, "~") : br.mode === "search" ? (c.model.where || ".") : Mime.label(c.name, c.dir)
            color: Theme.muted; font.pixelSize: 12; elide: Text.ElideMiddle
        }
    }
}
