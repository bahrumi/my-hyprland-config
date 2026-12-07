// Painel de propriedades (lado direito do conteudo): o item selecionado, a soma de varios, ou a pasta aberta.
// Os dados vem do ajudante 120 ms depois que a selecao assenta; o tamanho de pasta (du) e cancelado se a selecao muda.
import QtQuick
import QtQuick.Controls as Controls
import "util.js" as U

Item {
    id: pp
    property bool inspector: false
    signal dismissed()
    signal chooseApp()
    property bool permissions: false
    function focusAppAction(): void { if (changeApp.visible) changeApp.forceActiveFocus() }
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
        function onDefaultResult(requestId, fileType, result) {
            if (!result.error && pp.info?.type === fileType && !pp.inspector)
                pp.info = Object.assign({}, pp.info, { defaultApp: result.app })
        }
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
        permissions = false; info = null; du = null; snippet = ""; err = ""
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
        if (one) { const p = one.path; infoId = Helper.req("info", { path: p, includeDefault: !inspector }, r => {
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

    Frost { anchors.fill: parent; visible: pp.inspector; radius: 14; sheen: 0.7; liquidRadius: 18; lens: false }
    Item {
        id: heading
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: pp.inspector ? 42 : 0
        visible: pp.inspector
        Txt {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            text: "Inspetor"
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
            x: pp.inspector ? 14 : 18; y: pp.inspector ? 4 : 14
            width: parent.width - 2 * x
            spacing: 12
            Item {
                width: parent.width
                height: Math.max(identityIcon.height, names.height) + 4
                FileIcon {
                    id: identityIcon
                    anchors.verticalCenter: parent.verticalCenter
                    size: pp.inspector ? 40 : 54
                    name: pp.one?.name ?? "itens"; path: pp.one?.path ?? ""
                    dir: !!pp.one?.dir
                    tint: dir ? pp.colors[path] ?? "" : ""
                }
                Column {
                    id: names
                    anchors { verticalCenter: parent.verticalCenter; left: identityIcon.right; leftMargin: 12; right: parent.right }
                    spacing: 3
                    Txt {
                        width: parent.width; textFormat: Text.PlainText
                        text: pp.one?.name ?? (pp.rows.length + " itens selecionados")
                        font.pixelSize: pp.inspector ? 16 : 21; font.weight: Font.DemiBold
                        wrapMode: Text.WrapAnywhere
                    }
                    Txt {
                        width: parent.width; color: Theme.muted; wrapMode: Text.Wrap
                        text: pp.one ? Mime.label(pp.one.name, pp.one.dir, pp.one.path) : ""
                        visible: !!text
                    }
                }
            }
            Row {
                id: tabs
                width: parent.width
                visible: !!pp.info?.octal && !!pp.one
                spacing: 4
                Repeater {
                    id: tabRepeater
                    model: ["Geral", "Permissões"]
                    Controls.Button {
                        id: tab
                        required property int index
                        required property string modelData
                        width: Math.max(76, label.implicitWidth + 24); height: 32
                        readonly property bool current: pp.permissions === (index === 1)
                        Accessible.role: Accessible.PageTab
                        Accessible.selected: current
                        onClicked: pp.permissions = index === 1
                        Keys.onLeftPressed: { pp.permissions = false; tabRepeater.itemAt(0).forceActiveFocus() }
                        Keys.onRightPressed: { pp.permissions = true; tabRepeater.itemAt(1).forceActiveFocus() }
                        contentItem: Txt {
                            id: label; text: tab.modelData; font.weight: Font.Medium
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            color: tab.current ? Theme.containerInk : Theme.text
                        }
                        background: Rectangle {
                            radius: Theme.radius
                            color: tab.current ? Theme.container : tab.hovered ? Theme.hover : "transparent"
                            border.width: tab.visualFocus ? 1 : 0; border.color: Theme.accent
                        }
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: page.height + 24
                radius: Theme.frostR
                color: Theme.glassy(Theme.bg)
                border.width: 1; border.color: Theme.line
                Frost { anchors.fill: parent; visible: Theme.glass && !pp.inspector; radius: parent.radius; sheen: 0.65; lens: false }
                Column {
                    id: page
                    x: 14; y: 12; width: parent.width - 28; spacing: 10
                    Txt { width: parent.width; visible: pp.err !== ""; text: pp.err; color: Theme.danger; wrapMode: Text.Wrap }
                    Column {
                        width: parent.width; spacing: 9; visible: !pp.permissions
                        Item {
                            width: parent.width; height: Math.max(changeApp.height, appLabel.height)
                            visible: !pp.inspector && !!pp.info?.regular
                            Column {
                                id: appLabel
                                anchors { left: parent.left; right: changeApp.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                spacing: 2
                                Txt { text: "Aplicativo padrão"; color: Theme.muted; font.pixelSize: 12 }
                                Txt {
                                    width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                    font.weight: Font.Medium
                                    text: pp.info?.defaultApp?.name ?? (pp.info?.nativeType ? "Executar como programa" : "Nenhum definido")
                                }
                            }
                            Btn {
                                id: changeApp
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: "Alterar…"; activeFocusOnTab: true
                                border.width: activeFocus ? 1 : 0; border.color: Theme.accent
                                Keys.onSpacePressed: clicked(); Keys.onReturnPressed: clicked()
                                onClicked: pp.chooseApp()
                            }
                        }
                        Controls.AbstractButton {
                            id: execute
                            width: parent.width; padding: 0
                            height: Math.max(30, contentItem.implicitHeight)
                            visible: !!pp.info?.mine && !!pp.one && !pp.one.dir
                            readonly property bool runs: !!pp.info && (pp.info.bits & 0o111) !== 0
                            Accessible.role: Accessible.CheckBox
                            Accessible.checkable: true; Accessible.checked: runs
                            text: "Permitir executar como programa"
                            // Mostra o modo confirmado pelo chmod, inclusive se outro painel o mudar.
                            onClicked: pp.setBits(runs ? pp.info.bits & ~0o111 : pp.info.bits | ((pp.info.bits & 0o444) >> 2))
                            contentItem: Txt {
                                text: execute.text; rightPadding: 48; wrapMode: Text.Wrap
                                verticalAlignment: Text.AlignVCenter
                            }
                            indicator: Rectangle {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                width: 34; height: 20; radius: 10
                                color: execute.runs ? Theme.accent : Theme.fillHi
                                border.width: 1; border.color: execute.visualFocus ? Theme.accent : Theme.muted
                                Rectangle {
                                    x: execute.runs ? 17 : 3; anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14; radius: 7
                                    color: execute.runs ? Theme.accentText : Theme.muted
                                }
                            }
                        }
                        Rectangle { width: parent.width; height: 1; color: Theme.line; visible: !pp.inspector && !!pp.info?.regular }
                        Kv { k: "Tamanho"; v: pp.du ? U.size(pp.du.bytes) : (pp.one && !pp.one.dir && pp.info ? U.size(pp.info.size) : (pp.duId ? "calculando…" : "")) }
                        Kv { k: "Conteúdo"; v: pp.du && (pp.du.files + pp.du.dirs) > 0 ? (pp.du.files + (pp.du.files === 1 ? " arquivo" : " arquivos") + (pp.du.dirs ? ", " + pp.du.dirs + (pp.du.dirs === 1 ? " pasta" : " pastas") : "")) : "" }
                        Kv { k: "Local"; v: pp.one ? Helper.parent(pp.one.path).replace(Places.home, "~") : ""; mono: true }
                        Kv { k: "Link para"; v: pp.info ? pp.info.target : ""; mono: true }
                        Kv { k: "Modificado"; v: pp.info ? U.full(pp.info.mtime * 1000) : "" }
                        Kv { k: "Acessado"; v: pp.info ? U.full(pp.info.atime * 1000) : "" }
                        Kv { k: "Criado"; v: pp.info && pp.info.btime ? U.full(pp.info.btime * 1000) : "" }
                        Kv { k: "Formato"; v: pp.info && pp.one && !pp.one.dir && pp.info.desc !== Mime.label(pp.one.name, false, pp.one.path) ? pp.info.desc : "" }
                        Kv { k: "Tipo MIME"; v: pp.info ? pp.info.type : ""; mono: true }
                    }
                    // permissoes: dono, grupo e outros x ler, escrever, executar (pasta: entrar). So o dono (ou o root) muda
                    Column {
                        visible: pp.permissions && !!pp.info && !!pp.one && pp.info.octal !== ""
                        width: parent.width
                        spacing: 8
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
                                    width: c === 0 ? 48 : Math.floor((page.width - 48) / 3)
                                    height: 18
                                    Txt {
                                        visible: parent.r === 0 || parent.c === 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: parent.c === 0 ? 0 : Math.round((parent.width - implicitWidth) / 2)
                                        text: parent.r === 0 ? ["", "Ler", "Escrever", pp.one && pp.one.dir ? "Entrar" : "Executar"][parent.c] : ["", "Dono", "Grupo", "Outros"][parent.r]
                                        color: parent.r === 0 ? Theme.muted : Theme.text
                                        font.pixelSize: parent.r === 0 ? 11 : 12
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
                    Kv { visible: pp.permissions && !!pp.info; k: "Dono"; v: pp.info ? pp.info.owner + " · " + pp.info.group : "" }
                    // A geometria da previa vem da imagem ou do texto, sem depender da altura do painel.
                    Image {
                        id: big
                        width: page.width
                        height: Math.min(200, Math.max(90, width * implicitHeight / Math.max(1, implicitWidth)))
                        source: pp.thumbSrc
                        sourceSize: Qt.size(560, 400)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: !pp.permissions && status === Image.Ready
                    }
                    Rectangle {
                        id: snip
                        width: page.width
                        height: Math.max(48, Math.min(190, snippetText.implicitHeight + 20))
                        visible: !pp.permissions && big.status !== Image.Ready && pp.snippet !== ""
                        radius: Theme.radius
                        color: Theme.fill
                        clip: true
                        Text {
                            id: snippetText
                            x: 12; y: 10
                            width: page.width - 24
                            text: pp.snippet
                            textFormat: pp.snippetRich ? Text.RichText : Text.PlainText
                            color: Theme.text
                            font.family: Theme.mono
                            font.pixelSize: 12
                            wrapMode: Text.NoWrap
                        }
                    }
                }
            }
        }
    }
    component Bit: Rectangle {
        property int bit
        readonly property bool on: !!pp.info && (pp.info.bits & bit) !== 0
        readonly property bool can: !!pp.info && pp.info.mine
        width: 18; height: 18; radius: 5
        color: on ? Theme.accent : "transparent"
        activeFocusOnTab: visible && can
        Accessible.role: Accessible.CheckBox; Accessible.checkable: true; Accessible.checked: on
        Accessible.name: ["Dono", "Grupo", "Outros"][parent.r - 1] + " · " + ["Ler", "Escrever", pp.one?.dir ? "Entrar" : "Executar"][parent.c - 1]
        Accessible.onToggleAction: if (can) pp.setBits(pp.info.bits ^ bit)
        Keys.onSpacePressed: if (can) pp.setBits(pp.info.bits ^ bit)
        border.width: activeFocus ? 2 : on ? 0 : 1.5
        border.color: activeFocus ? Theme.text : Theme.muted
        opacity: can ? 1 : 0.5
        Glyph { anchors.centerIn: parent; visible: parent.on; name: "check"; size: 14; color: Theme.accentText }
        TapHandler { enabled: parent.can; onTapped: pp.setBits(pp.info.bits ^ parent.bit) }
        HoverHandler { enabled: parent.can; cursorShape: Qt.PointingHandCursor }
    }
    component Kv: Item {
        id: pair
        property string k
        property string v
        property bool mono: false
        readonly property bool stacked: width < 245
        width: parent.width
        visible: v !== ""
        height: stacked ? key.height + val.height + 2 : Math.max(key.height, val.height)
        Txt { id: key; width: pair.stacked ? parent.width : 82; text: pair.k; color: Theme.muted; font.pixelSize: 12 }
        Txt {
            id: val
            x: pair.stacked ? 0 : key.width + 8; y: pair.stacked ? key.height + 2 : 0
            width: parent.width - x; text: pair.v; textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
            font.family: pair.mono ? Theme.mono : Theme.font; font.pixelSize: pair.mono ? 12 : 13
        }
    }
}
