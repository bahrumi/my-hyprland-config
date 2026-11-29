// Painel de propriedades (lado direito do conteudo): o item selecionado, a soma de varios, ou a pasta aberta.
// Os dados vem do ajudante 120 ms depois que a selecao assenta; o tamanho de pasta (du) e cancelado se a selecao muda.
import QtQuick
import QtQuick.Controls as Controls
import "util.js" as U

Item {
    id: pp
    property bool inspector: false
    signal dismissed()
    property var rows: []
    property string folder
    property var colors: ({})
    property var info: null
    property var du: null
    property int duId: 0
    property string snippet: ""
    property string err: ""
    property int infoId: 0
    property int readId: 0
    function setBits(b: int): void {
        if (one && info && info.mine) { err = ""; Helper.setPermissions(one.path, b) }
    }
    Connections {
        target: Helper
        function onPermissionsResult(path, result) {
            if (!pp.one || pp.one.path !== path || !pp.info) return
            if (result.error) { pp.err = "Não foi possível mudar as permissões. " + result.error; return }
            pp.info = Object.assign({}, pp.info, { bits: result.bits, mode: result.mode, octal: result.octal })
        }
    }
    property bool snippetRich: false
    readonly property var one: rows.length === 1 ? rows[0] : (rows.length === 0 && folder !== "trash:" ? { path: folder, name: Places.title(folder), dir: true } : null)
    function cancelReads(): void {
        for (const id of [infoId, readId, duId]) if (id) Helper.cancelReq(id)
        infoId = 0; readId = 0; duId = 0
    }
    function schedule(): void {
        cancelReads()
        info = null; du = null; snippet = ""; err = ""
        if (visible) refresh.restart()
        else refresh.stop()
    }
    onRowsChanged: schedule()
    onFolderChanged: schedule()
    Component.onDestruction: cancelReads()
    Timer { id: refresh; interval: 120; onTriggered: pp.load() }
    function load(): void {
        const paths = rows.length ? rows.map(r => r.path) : (folder === "trash:" ? [] : [folder])
        if (!paths.length) return
        if (one) { const p = one.path; infoId = Helper.req("info", { path: p }, r => {
            pp.infoId = 0
            if (r.error) pp.err = "Não foi possível ler as propriedades. " + r.error
            else pp.info = r
        }) }
        if (one && !one.dir && Art.textual(one.name, one.path)) {
            const sp = one.path
            readId = Helper.req("read", { path: sp, max: 2500, ext: Mime.suffix(one.name), hl: Art.hl }, r => {
                pp.readId = 0
                if (r.error || r.binary) return
                const lines = (r.html || r.text || "").split("\n").slice(0, 16).join("\n")
                pp.snippetRich = !!r.html
                pp.snippet = r.html && !lines.endsWith("</pre>") ? lines + "</pre>" : lines
            })
        }
        if (rows.length !== 1 || one.dir) duId = Helper.req("du", { paths: paths }, r => { pp.duId = 0; if (!r.error) pp.du = r })
    }
    readonly property string thumbSrc: one && !one.dir && Mime.thumbable(one.name) ? (Helper.thumbRev, Helper.thumb(one.path, 256, info ? info.mtime * 1000 : 0) ?? "") : ""
    onInfoChanged: if (info && one && !one.dir && Mime.thumbable(one.name)) Helper.want(one.path, 256, info.mtime * 1000)

    Frost { anchors.fill: parent; visible: pp.inspector; radius: 14; sheen: 0.7 }
    Item {
        id: heading
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: 42
        Txt {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            text: pp.inspector ? "Inspetor" : "Propriedades"
            font.pixelSize: 15; font.weight: Font.DemiBold
        }
        IconBtn {
            visible: pp.inspector
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: 30; height: 30; icon: "close"; tip: "Fechar inspetor"
            onClicked: pp.dismissed()
        }
    }
    Flickable {
        anchors { top: heading.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 1 }
        Controls.ScrollBar.vertical: Controls.ScrollBar {}
        contentHeight: col.height + 30
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            id: col
            x: 18; y: 8
            width: parent.width - 36
            spacing: 14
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
            // atalho do caso comum: chmod +x / -x (so onde ja pode ler)
            Btn {
                anchors.horizontalCenter: parent.horizontalCenter
                activeFocusOnTab: true
                border.width: activeFocus ? 1 : 0
                border.color: Theme.accent
                Keys.onReturnPressed: clicked()
                Keys.onSpacePressed: clicked()
                visible: !!pp.info && pp.info.mine && !!pp.one && !pp.one.dir
                readonly property bool runs: !!pp.info && (pp.info.bits & 0o111) !== 0
                text: runs ? "Não permitir executar" : "Permitir executar como programa"
                icon: runs ? "close" : "play"
                onClicked: pp.setBits(runs ? pp.info.bits & ~0o111 : pp.info.bits | ((pp.info.bits & 0o444) >> 2))
            }
            Txt { width: parent.width; visible: pp.err !== ""; text: pp.err; color: Theme.danger; wrapMode: Text.Wrap }
            // previa: miniatura na largura do painel, trecho do texto com realce, ou o icone
            Item {
                width: parent.width
                visible: !!pp.one
                height: big.visible ? Math.min(200, Math.max(90, width * big.implicitHeight / Math.max(1, big.implicitWidth))) : snip.visible ? Math.max(48, Math.min(190, snippetText.implicitHeight + 20)) : 116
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
                        id: snippetText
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
