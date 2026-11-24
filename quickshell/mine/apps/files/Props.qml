// Painel de propriedades (lado direito do conteudo): o item selecionado, a soma de varios, ou a pasta aberta.
// Os dados vem do ajudante 120 ms depois que a selecao assenta; o tamanho de pasta (du) e cancelado se a selecao muda.
import QtQuick
import "util.js" as U

Item {
    id: pp
    property var rows: []
    property string folder
    property var colors: ({})
    property var info: null
    property var du: null
    property int duId: 0
    property string snippet: ""
    property string err: ""
    signal permsChanged()   // FilesWindow: o Browser recarrega os executaveis da pasta (icone)
    function setBits(b: int): void {
        const p = one ? one.path : ""
        if (!p || !info) return
        err = ""
        Helper.req("chmod", { path: p, mode: b }, r => {
            if (!pp.one || pp.one.path !== p) return
            if (r.error) { pp.err = "Não foi possível mudar: " + r.error; return }
            pp.info = Object.assign({}, pp.info, { bits: r.bits, mode: r.mode, octal: r.octal })
            pp.permsChanged()
        })
    }
    property bool snippetRich: false
    readonly property var one: rows.length === 1 ? rows[0] : (rows.length === 0 && folder !== "trash:" ? { path: folder, name: Places.title(folder), dir: true } : null)
    onRowsChanged: refresh.restart()
    onFolderChanged: refresh.restart()
    onVisibleChanged: if (visible) refresh.restart()
    Timer { id: refresh; interval: 120; onTriggered: pp.load() }
    function load(): void {
        if (!visible) return
        if (duId) { Helper.cancelReq(duId); duId = 0 }
        info = null; du = null; snippet = ""; err = ""
        const paths = rows.length ? rows.map(r => r.path) : (folder === "trash:" ? [] : [folder])
        if (!paths.length) return
        if (one) { const p = one.path; Helper.req("info", { path: p }, r => { if (pp.one && pp.one.path === p) pp.info = r.error ? null : r }) }
        if (one && !one.dir && Art.textual(one.name, one.path)) {
            const sp = one.path
            Helper.req("read", { path: sp, max: 2500, ext: Mime.suffix(one.name), hl: Art.hl }, r => {
                if (!pp.one || pp.one.path !== sp || r.error || r.binary) return
                const lines = (r.html || r.text || "").split("\n").slice(0, 16).join("\n")
                pp.snippetRich = !!r.html
                pp.snippet = r.html && !lines.endsWith("</pre>") ? lines + "</pre>" : lines
            })
        }
        if (rows.length !== 1 || one.dir) duId = Helper.req("du", { paths: paths }, r => { pp.duId = 0; if (!r.error) pp.du = r })
    }
    readonly property string thumbSrc: one && !one.dir && Mime.thumbable(one.name) ? (Helper.thumbRev, Helper.thumb(one.path, 256, info ? info.mtime * 1000 : 0) ?? "") : ""
    onInfoChanged: if (info && one && !one.dir && Mime.thumbable(one.name)) Helper.want(one.path, 256, info.mtime * 1000)

    Frost { anchors.fill: parent; radius: 14; sheen: 0.7 }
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
            // previa: miniatura na largura do painel, trecho do texto com realce, ou o icone
            Item {
                width: parent.width
                height: big.visible ? Math.min(200, Math.max(90, width * big.implicitHeight / Math.max(1, big.implicitWidth))) : snip.visible ? 190 : 116
                Image {
                    id: big
                    anchors.fill: parent
                    source: pp.thumbSrc
                    sourceSize: Qt.size(560, 400)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready && pp.thumbSrc !== ""
                }
                Rectangle {
                    id: snip
                    anchors.fill: parent
                    visible: !big.visible && pp.snippet !== ""
                    radius: Theme.radius
                    color: Theme.track
                    clip: true
                    Text {
                        x: 12; y: 10
                        width: parent.width - 24
                        text: pp.snippet
                        textFormat: pp.snippetRich ? Text.RichText : Text.PlainText
                        color: Theme.text
                        font.family: Theme.mono
                        font.pixelSize: 11
                        wrapMode: Text.NoWrap
                    }
                }
                FileIcon {
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round((parent.height - height) / 2)
                    visible: !big.visible && !snip.visible
                    size: 96
                    name: pp.one ? pp.one.name : "itens"
                    path: pp.one ? pp.one.path : ""
                    dir: pp.one ? pp.one.dir : true
                    tint: pp.one && pp.one.dir ? (pp.colors[pp.one.path] ?? "") : ""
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
                // executavel/script: o rotulo proprio (a descricao do gio vem em ingles para binarios)
                readonly property string k: pp.one && !pp.one.dir ? Mime.kind(pp.one.name, pp.one.path) : ""
                text: pp.one && pp.one.dir ? "Pasta" : k === "exec" || k === "script" ? Mime.label(pp.one.name, false, pp.one.path) : pp.info ? pp.info.desc : (pp.one ? Mime.label(pp.one.name, pp.one.dir, pp.one.path) : "")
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
            // permissoes: dono, grupo e outros x ler, escrever, executar (pasta: entrar). So o dono (ou o root) muda
            Column {
                visible: !!pp.info && !!pp.one && pp.info.octal !== ""
                width: parent.width
                spacing: 8
                Txt { text: "Permissões"; color: Theme.muted; font.pixelSize: 11; font.weight: Font.DemiBold }
                Grid {
                    columns: 4
                    columnSpacing: 0
                    rowSpacing: 7
                    Repeater {
                        model: 16
                        Item {
                            required property int index
                            readonly property int r: Math.floor(index / 4)
                            readonly property int c: index % 4
                            width: c === 0 ? 48 : Math.floor((col.width - 48) / 3)
                            height: 18
                            Txt {
                                visible: parent.r === 0 || parent.c === 0
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.c === 0 ? 0 : Math.round((parent.width - implicitWidth) / 2)
                                text: parent.r === 0 ? ["", "Ler", "Escrever", pp.one && pp.one.dir ? "Entrar" : "Executar"][parent.c] : ["", "Dono", "Grupo", "Outros"][parent.r]
                                color: parent.r === 0 ? Theme.muted : Theme.text
                                font.pixelSize: parent.r === 0 ? 10 : 12
                            }
                            Bit {
                                visible: parent.r > 0 && parent.c > 0
                                anchors.centerIn: parent
                                bit: (4 >> (parent.c - 1)) << (3 * (3 - parent.r))
                            }
                        }
                    }
                }
                Txt {
                    width: parent.width
                    text: pp.info ? pp.info.mode + "  ·  " + pp.info.octal + (pp.info.mine ? "" : "  ·  só o dono pode mudar") : ""
                    color: Theme.muted; font.family: Theme.mono; font.pixelSize: 11; wrapMode: Text.Wrap
                }
                Txt { width: parent.width; visible: pp.err !== ""; text: pp.err; color: Theme.danger; font.pixelSize: 11; wrapMode: Text.Wrap }
                // atalho do caso comum: chmod +x / -x (so onde ja pode ler)
                Btn {
                    visible: !!pp.info && pp.info.mine && !!pp.one && !pp.one.dir
                    readonly property bool runs: !!pp.info && (pp.info.bits & 0o111) !== 0
                    text: runs ? "Não permitir executar" : "Permitir executar como programa"
                    icon: runs ? "close" : "play"
                    onClicked: pp.setBits(runs ? pp.info.bits & ~0o111 : pp.info.bits | ((pp.info.bits & 0o444) >> 2))
                }
            }
            Kv { k: "Dono"; v: pp.info ? pp.info.owner + " · " + pp.info.group : "" }
        }
    }
    component Bit: Rectangle {
        property int bit
        readonly property bool on: !!pp.info && (pp.info.bits & bit) !== 0
        readonly property bool can: !!pp.info && pp.info.mine
        width: 18; height: 18; radius: 5
        color: on ? Theme.accent : "transparent"
        border.width: on ? 0 : 1.5
        border.color: Theme.muted
        opacity: can ? 1 : 0.5
        Glyph { anchors.centerIn: parent; visible: parent.on; name: "check"; size: 14; color: Theme.accentText }
        TapHandler { enabled: parent.can; onTapped: pp.setBits(pp.info.bits ^ parent.bit) }
        HoverHandler { enabled: parent.can; cursorShape: Qt.PointingHandCursor }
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
