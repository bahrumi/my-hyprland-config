// Painel de propriedades (lado direito do conteudo): o item selecionado, a soma de varios, ou a pasta aberta.
// Os dados vem do ajudante 120 ms depois que a selecao assenta; o tamanho de pasta (du) e cancelado se a selecao muda.
import QtQuick
import "util.js" as U

Item {
    id: pp
    property var rows: []
    property string folder
    property var info: null
    property var du: null
    property int duId: 0
    readonly property var one: rows.length === 1 ? rows[0] : (rows.length === 0 && folder !== "trash:" ? { path: folder, name: Places.title(folder), dir: true } : null)
    onRowsChanged: refresh.restart()
    onFolderChanged: refresh.restart()
    onVisibleChanged: if (visible) refresh.restart()
    Timer { id: refresh; interval: 120; onTriggered: pp.load() }
    function load(): void {
        if (!visible) return
        if (duId) { Helper.cancelReq(duId); duId = 0 }
        info = null; du = null
        const paths = rows.length ? rows.map(r => r.path) : (folder === "trash:" ? [] : [folder])
        if (!paths.length) return
        if (one) { const p = one.path; Helper.req("info", { path: p }, r => { if (pp.one && pp.one.path === p) pp.info = r.error ? null : r }) }
        if (rows.length !== 1 || one.dir) duId = Helper.req("du", { paths: paths }, r => { pp.duId = 0; if (!r.error) pp.du = r })
    }
    readonly property string thumbSrc: one && !one.dir && Mime.thumbable(one.name) ? (Helper.thumbRev, Helper.thumb(one.path, 256, info ? info.mtime * 1000 : 0) ?? "") : ""
    onInfoChanged: if (info && one && !one.dir && Mime.thumbable(one.name)) Helper.want(one.path, 256, info.mtime * 1000)

    Rectangle { width: 1; height: parent.height; color: Theme.line }
    Flickable {
        anchors { fill: parent; leftMargin: 1 }
        contentHeight: col.height + 30
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            id: col
            x: 18; y: 18
            width: parent.width - 36
            spacing: 14
            Item {
                width: parent.width
                height: 128
                Image {
                    id: big
                    anchors.centerIn: parent
                    width: 120; height: 120
                    source: pp.thumbSrc
                    sourceSize: Qt.size(240, 240)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready
                }
                Image {
                    anchors.centerIn: parent
                    width: 96; height: 96
                    visible: !big.visible
                    source: pp.one ? Mime.icon(pp.one.name, pp.one.dir, pp.one.path) : Mime.first(["folder"])
                    sourceSize: Qt.size(96, 96)
                    asynchronous: true
                }
            }
            Txt {
                width: parent.width
                text: pp.one ? pp.one.name : (pp.rows.length + " itens selecionados")
                font.pixelSize: 15; font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAnywhere
            }
            Txt {
                width: parent.width; topPadding: -10
                text: pp.one && pp.one.dir ? "Pasta" : pp.info ? pp.info.desc : (pp.one ? Mime.label(pp.one.name, pp.one.dir) : "")
                color: Theme.muted; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            }
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            Kv { k: "Tamanho"; v: pp.du ? U.size(pp.du.bytes) : (pp.one && !pp.one.dir && pp.info ? U.size(pp.info.size) : (pp.duId ? "calculando…" : "")) }
            Kv { k: "Conteúdo"; v: pp.du && (pp.du.files + pp.du.dirs) > 0 ? (pp.du.files + (pp.du.files === 1 ? " arquivo" : " arquivos") + (pp.du.dirs ? ", " + pp.du.dirs + (pp.du.dirs === 1 ? " pasta" : " pastas") : "")) : "" }
            Kv { k: "Local"; v: pp.one ? Helper.parent(pp.one.path).replace(Places.home, "~") : ""; mono: true }
            Kv { k: "Link para"; v: pp.info ? pp.info.target : ""; mono: true }
            Kv { k: "Modificado"; v: pp.info ? U.full(pp.info.mtime * 1000) : "" }
            Kv { k: "Acessado"; v: pp.info ? U.full(pp.info.atime * 1000) : "" }
            Kv { k: "Criado"; v: pp.info && pp.info.btime ? U.full(pp.info.btime * 1000) : "" }
            Kv { k: "Tipo"; v: pp.info ? pp.info.type : ""; mono: true }
            Kv { k: "Permissões"; v: pp.info ? pp.info.mode + "  (" + pp.info.octal + ")" + (pp.info.canWrite ? "" : " · só leitura") : ""; mono: true }
            Kv { k: "Dono"; v: pp.info ? pp.info.owner + " · " + pp.info.group : "" }
        }
    }
    component Kv: Column {
        property string k
        property string v
        property bool mono: false
        visible: v !== ""
        width: parent.width
        spacing: 2
        Txt { text: parent.k; color: Theme.muted; font.pixelSize: 11; font.weight: Font.DemiBold }
        Txt { width: parent.width; text: parent.v; wrapMode: Text.WrapAnywhere; font.family: parent.mono ? Theme.mono : Theme.font; font.pixelSize: parent.mono ? 12 : 13 }
    }
}
