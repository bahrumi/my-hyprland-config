// O mesmo seletor atende o menu Abrir com e as propriedades. A lista so existe enquanto estiver aberto.
import QtQuick
import QtQuick.Controls as Controls

FocusScope {
    id: picker
    required property string path
    property bool forDefault: false
    signal dismissed()
    signal finished()
    property alias query: search.text
    property string fileType: ""
    property var apps: []
    property string defaultId: ""
    property string error: ""
    property int readId: 0
    property int writeId: 0
    readonly property var matches: {
        const term = query.trim().toLocaleLowerCase()
        return term ? apps.filter(a => a.name.toLocaleLowerCase().includes(term)) : apps
    }

    Component.onCompleted: {
        readId = Helper.req("apps", { path: path }, r => {
            readId = 0
            if (r.error) { error = r.error; return }
            fileType = r.type
            defaultId = r.default?.id ?? ""
            apps = (r.default ? [r.default] : []).concat(r.apps)
            list.currentIndex = apps.length ? 0 : -1
        })
        search.forceActiveFocus()
    }
    Component.onDestruction: if (readId) Helper.cancelReq(readId)
    function choose(app: var): void {
        if (!app || writeId) return
        error = ""
        if (forDefault || always.checked) {
            writeId = Helper.setDefault(path, fileType, app.id)
        } else {
            Helper.openWith(path, app.file)
            finished()
        }
    }
    Connections {
        target: Helper
        function onDefaultResult(requestId, type, result) {
            if (!result.error && type === picker.fileType) picker.defaultId = result.app.id
            if (requestId !== picker.writeId) return
            picker.writeId = 0
            if (result.error) { picker.error = result.error; return }
            if (!picker.forDefault) Helper.openWith(picker.path, result.app.file)
            picker.finished()
        }
    }
    Column {
        id: head
        width: parent.width
        spacing: 8
        Txt {
            visible: picker.forDefault
            width: parent.width; font.pixelSize: 19; font.weight: Font.DemiBold
            text: "Aplicativo padrão"
        }
        Txt {
            visible: picker.forDefault && !!picker.fileType
            width: parent.width; text: "Para todos os arquivos do tipo " + picker.fileType
            color: Theme.muted; wrapMode: Text.WrapAnywhere
        }
        Field {
            id: search
            width: parent.width
            placeholderText: "Buscar aplicativo"
            onTextChanged: list.currentIndex = picker.matches.length ? 0 : -1
            Keys.onDownPressed: if (list.count) list.forceActiveFocus()
            onAccepted: if (list.currentIndex >= 0) picker.choose(picker.matches[list.currentIndex])
        }
    }
    ListView {
        id: list
        anchors { top: head.bottom; bottom: foot.top; left: parent.left; right: parent.right; topMargin: 8; bottomMargin: 8 }
        clip: true; activeFocusOnTab: true; keyNavigationEnabled: true
        model: picker.matches
        boundsBehavior: Flickable.StopAtBounds
        Controls.ScrollBar.vertical: Controls.ScrollBar {}
        Keys.onReturnPressed: picker.choose(picker.matches[currentIndex])
        Keys.onEnterPressed: picker.choose(picker.matches[currentIndex])
        delegate: Rectangle {
            id: item
            required property var modelData
            required property int index
            width: ListView.view.width - 8; height: 40; radius: Theme.radius
            color: ListView.isCurrentItem ? Theme.tint(0.16) : hover.hovered ? Theme.fillHi : "transparent"
            border.color: Theme.accent; border.width: ListView.isCurrentItem && list.activeFocus ? 1 : 0
            Image {
                id: icon
                x: 9; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24
                source: item.modelData.icon.startsWith("/") ? Places.toUri(item.modelData.icon) : Mime.first([item.modelData.icon, "application-x-executable"])
                sourceSize: Qt.size(24, 24); asynchronous: true
            }
            Glyph { anchors.centerIn: icon; visible: icon.status !== Image.Ready; name: "apps"; size: 20; color: Theme.muted }
            Txt {
                anchors { left: icon.right; leftMargin: 10; right: badge.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: item.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
            }
            Txt {
                id: badge
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: item.modelData.id === picker.defaultId ? "Padrão" : ""; color: Theme.muted; font.pixelSize: 12
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: { list.currentIndex = item.index; list.forceActiveFocus() }
                onDoubleTapped: picker.choose(item.modelData)
            }
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.name
            Accessible.onPressAction: { list.currentIndex = index; list.forceActiveFocus() }
        }
    }
    Txt {
        anchors.centerIn: list; width: list.width; horizontalAlignment: Text.AlignHCenter
        visible: !list.count && !picker.error; color: Theme.muted; wrapMode: Text.Wrap
        text: picker.readId ? "Buscando aplicativos…" : picker.query ? "Nenhum aplicativo encontrado" : "Nenhum aplicativo disponível"
    }
    Column {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: 8
        Txt { width: parent.width; visible: !!picker.error; text: picker.error; textFormat: Text.PlainText; color: Theme.danger; wrapMode: Text.Wrap }
        Check {
            id: always; visible: !picker.forDefault; text: "Sempre usar para este tipo"
            activeFocusOnTab: true; Keys.onSpacePressed: checked = !checked
            Accessible.role: Accessible.CheckBox; Accessible.name: text; Accessible.checkable: true; Accessible.checked: checked
            Accessible.onToggleAction: checked = !checked
        }
        Row {
            anchors.right: parent.right; spacing: 8
            Btn {
                text: "Cancelar"; kind: "ghost"; enabled: !picker.writeId; activeFocusOnTab: true
                Keys.onReturnPressed: clicked(); Keys.onSpacePressed: clicked()
                border.width: activeFocus ? 1 : 0; border.color: Theme.accent
                onClicked: picker.dismissed()
            }
            Btn {
                text: picker.forDefault ? "Definir padrão" : "Abrir"; kind: "accent"
                enabled: !picker.writeId && list.currentIndex >= 0 && list.currentIndex < picker.matches.length
                activeFocusOnTab: true; Keys.onReturnPressed: clicked(); Keys.onSpacePressed: clicked()
                border.width: activeFocus ? 2 : 0; border.color: Theme.text
                onClicked: picker.choose(picker.matches[list.currentIndex])
            }
        }
    }
}
