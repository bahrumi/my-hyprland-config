// Pre-visualizacao com espaco (Quick Look): imagem, video e audio (PreviewMedia, carregado so quando precisa),
// texto e codigo, PDF (primeira pagina pelo ajudante) e pasta. Setas trocam o item; espaco ou Esc fecham.
import QtQuick
import QtQuick.Effects
import "util.js" as U

Item {
    id: pv
    anchors.fill: parent
    visible: false
    z: 40
    property var row: null
    property real prog: 1
    property string text: ""
    property string html: ""
    property bool binary: false
    property bool truncated: false
    property var du: null
    readonly property string kind: row ? (row.dir ? "dir" : Mime.kind(row.name, row.path)) : ""
    readonly property bool textual: row && !row.dir && (Art.textual(row.name) || kind === "" || kind === "svg")
    signal navigate(int dx, int dy)
    signal openIt
    function show(r: var): void { if (!visible) { visible = true; anim.restart() } row = r; load(); card.forceActiveFocus() }
    function close(): void { visible = false; row = null; text = "" }
    function load(): void {
        text = ""; html = ""; binary = false; truncated = false; du = null
        if (!row) return
        const p = row.path
        if (kind === "dir") Helper.req("du", { paths: [p] }, r => { if (pv.row && pv.row.path === p) pv.du = r })
        else if (kind === "pdf") Helper.want(p, 1400, 0)
        else if (textual && kind !== "svg") Helper.req("read", { path: p, max: 200000, ext: Mime.suffix(row.name), hl: Art.hl }, r => {
            if (!pv.row || pv.row.path !== p) return
            pv.text = r.text || ""; pv.html = r.html || ""; pv.binary = !!r.binary || !!r.error; pv.truncated = !!r.truncated
        })
    }
    NumberAnimation { id: anim; target: pv; property: "prog"; from: 0; to: 1; duration: Theme.dur(180); easing.type: Easing.OutCubic }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5 * pv.prog)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: pv.close(); onWheel: {} }
    }
    RectangularShadow { anchors.fill: card; radius: card.radius; blur: 36; offset.y: 10; color: Qt.rgba(0, 0, 0, 0.4); opacity: pv.prog; scale: card.scale }
    Rectangle {
        id: card
        width: Math.min(pv.width - 64, 1100)
        height: Math.min(pv.height - 64, 820)
        x: Math.round((pv.width - width) / 2)    // inteiro: o icone grande la dentro fica no pixel exato
        y: Math.round((pv.height - height) / 2)
        radius: Theme.radius + 6
        color: Theme.card
        border.width: 1
        border.color: Theme.line
        opacity: pv.prog
        scale: pv.prog >= 1 ? 1 : 0.94 + 0.06 * pv.prog
        clip: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Space || e.key === Qt.Key_Escape) pv.close()
            else if (e.key === Qt.Key_Left) pv.navigate(-1, 0)
            else if (e.key === Qt.Key_Right) pv.navigate(1, 0)
            else if (e.key === Qt.Key_Up) pv.navigate(0, -1)
            else if (e.key === Qt.Key_Down) pv.navigate(0, 1)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { pv.openIt(); pv.close() }
            else return
            e.accepted = true
        }
        MouseArea { anchors.fill: parent }
        Item {
            id: top
            width: parent.width; height: 56
            FileIcon {
                x: 18; anchors.verticalCenter: parent.verticalCenter
                size: 30
                name: pv.row ? pv.row.name : ""
                path: pv.row ? pv.row.path : ""
                dir: pv.row ? pv.row.dir : false
            }
            Column {
                x: 56; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 120
                Txt { width: parent.width; text: pv.row ? pv.row.name : ""; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                Txt {
                    width: parent.width
                    color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight
                    text: !pv.row ? "" : [Mime.label(pv.row.name, pv.row.dir, pv.row.path), pv.row.dir ? "" : U.size(pv.row.size),
                        pv.truncated ? "mostrando o começo" : ""].filter(x => x !== "").join(" · ")
                }
            }
            Row {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 4
                IconBtn { icon: "openNew"; tip: "Abrir (Enter)"; onClicked: { pv.openIt(); pv.close() } }
                IconBtn { icon: "close"; tip: "Fechar (Espaço)"; onClicked: pv.close() }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
        }
        Item {
            id: body
            anchors { fill: parent; topMargin: top.height }
            Image {
                id: img
                visible: pv.kind === "image" || pv.kind === "svg" || pv.kind === "pdf"
                anchors { fill: parent; margins: 16 }
                source: !pv.row ? "" : pv.kind === "pdf" ? (Helper.thumbRev, Helper.thumb(pv.row.path, 1400, 0) ?? "") : (visible ? Places.toUri(pv.row.path) : "")
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                autoTransform: true
            }
            Loader {
                anchors.fill: parent
                active: pv.visible && (pv.kind === "video" || pv.kind === "audio")
                source: "PreviewMedia.qml"
                onLoaded: { item.source = Places.toUri(pv.row.path); item.video = pv.kind === "video"; item.iconSrc = Mime.icon(pv.row.name, false, pv.row.path) }
            }
            Flickable {
                visible: pv.textual && pv.kind !== "svg" && !pv.binary && pv.text !== ""
                anchors { fill: parent; margins: 2 }
                contentHeight: te.height
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: te
                    width: parent.width
                    padding: 18
                    text: pv.html !== "" ? pv.html : pv.text
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: Theme.mono
                    font.pixelSize: 12
                    textFormat: pv.html !== "" ? TextEdit.RichText : TextEdit.PlainText
                }
            }
            Column {
                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - height) / 2)
                spacing: 12
                visible: pv.kind === "dir" || (!img.visible && pv.kind !== "video" && pv.kind !== "audio" && (pv.binary || (!pv.textual)))
                FileIcon { x: Math.round((parent.width - width) / 2); size: 128; name: pv.row ? pv.row.name : ""; path: pv.row ? pv.row.path : ""; dir: pv.row ? pv.row.dir : false }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Theme.muted
                    text: pv.kind === "dir" ? (pv.du ? (pv.du.files + " arquivos, " + pv.du.dirs + " pastas · " + U.size(pv.du.bytes)) : "calculando…") : "Sem pré-visualização"
                }
            }
            Txt {
                anchors.centerIn: parent
                visible: img.visible && img.status !== Image.Ready
                text: pv.kind === "pdf" ? "Renderizando a primeira página…" : "Carregando…"
                color: Theme.muted
            }
        }
    }
}
