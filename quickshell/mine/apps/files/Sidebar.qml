// Barra lateral (sobre o vidro da moldura): Locais, Favoritos (bookmarks do GTK) e Dispositivos (montar/ejetar).
// Icones na cor de destaque (Apple HIG, Sidebars); o lugar aberto fica marcado com o destaque suave.
import QtQuick

Item {
    id: sb
    property string current
    property int topPad: 0       // espaco no topo para os botoes da janela (do lado esquerdo, como no Finder)
    signal go(string path)
    signal aside(string path)    // clique do meio: aba nova
    signal menuAt(var entry, real x, real y)

    function mountAndGo(d: var): void {
        if (d.mounted) { go(d.path); return }
        Helper.req("mount", { key: d.key }, r => { if (r.error) Helper.note(r.error, false, true); else if (r.path) sb.go(r.path) })
    }
    function eject(d: var): void {
        const leaving = sb.current === d.path || sb.current.startsWith(d.path + "/")
        Helper.req(d.canEject ? "eject" : "unmount", { key: d.key }, r => {
            if (r.error) Helper.note(r.error, false, true)
            else { Helper.note("“" + d.name + "” pode ser removido", false, false); if (leaving) sb.go(Places.home) }
        })
    }

    Flickable {
        anchors.fill: parent
        anchors.topMargin: 8 + sb.topPad
        contentHeight: col.height + 16
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            id: col
            x: 10
            width: parent.width - 20
            spacing: 1
            Head { text: "Locais"; first: true }
            Repeater { model: Places.places; delegate: Entry { required property var modelData; name: modelData.name; icon: modelData.icon; path: modelData.path } }
            Entry { name: "Lixeira"; icon: "trash"; path: "trash:" }
            Head { text: "Favoritos"; visible: Places.favorites.length > 0 }
            Repeater {
                model: Places.favorites
                delegate: Entry { required property var modelData; name: modelData.name; icon: "star"; path: modelData.path; fav: true }
            }
            Head { text: "Dispositivos" }
            Entry { name: "Sistema de arquivos"; icon: "monitor"; path: "/" }
            Repeater {
                model: Helper.devices
                delegate: Entry {
                    required property var modelData
                    dev: modelData
                    name: modelData.name
                    icon: modelData.removable ? "usb" : "disk"
                    path: modelData.path || ""
                    dim: !modelData.mounted
                }
            }
        }
    }

    component Head: Txt {
        property bool first: false
        width: parent.width
        leftPadding: 10
        topPadding: first ? 4 : 14
        bottomPadding: 4
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: Theme.muted
    }
    component Entry: Rectangle {
        id: e
        property string name
        property string icon
        property string path
        property bool fav: false
        property bool dim: false
        property var dev: null
        readonly property bool on: path !== "" && sb.current === path
        width: parent.width
        height: 38
        radius: 12
        color: on ? "transparent" : drop.containsDrag ? Theme.tint(0.14) : ma.containsMouse ? Theme.hover : "transparent"
        Behavior on color { enabled: e.visible; ColorAnimation { duration: 110 } }
        Frost { anchors.fill: parent; visible: e.on; radius: 12; sheen: 0.6; upper: Theme.pillTop; lower: Theme.pillBot; liquidRadius: height / 2; lens: false; prominent: true }
        Glyph { x: 11; anchors.verticalCenter: parent.verticalCenter; name: e.icon; size: 18; color: e.on ? Theme.accent : e.dim ? Theme.muted : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.78) }
        Txt {
            x: 40
            width: parent.width - x - (ej.visible ? 34 : 10)
            anchors.verticalCenter: parent.verticalCenter
            text: e.name
            elide: Text.ElideRight
            color: e.dim ? Theme.muted : Theme.text
            font.weight: e.on ? Font.DemiBold : Font.Normal
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => {
                if (m.button === Qt.RightButton) { const p = mapToItem(sb, m.x, m.y); sb.menuAt({ name: e.name, path: e.path, fav: e.fav, dev: e.dev }, p.x, p.y); return }
                if (m.button === Qt.MiddleButton) { if (e.path !== "") sb.aside(e.path); return }
                if (e.dev) sb.mountAndGo(e.dev); else sb.go(e.path)
            }
        }
        IconBtn {
            id: ej
            visible: !!e.dev && e.dev.mounted && (e.dev.canEject || e.dev.canUnmount)
            anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
            width: 30; height: 30
            icon: "eject"; size: 16; tone: Theme.muted
            tip: e.dev && e.dev.canEject ? "Ejetar" : "Desmontar"
            onClicked: sb.eject(e.dev)
        }
        // soltar arquivos num lugar: move (de dentro) ou copia (de outro app)
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: e.path !== "" && e.path !== "trash:"
            onEntered: d => { if (!d.hasUrls) d.accepted = false }
            onDropped: d => {
                const ps = d.urls.map(u => u.toString()).filter(u => u.startsWith("file://")).map(u => Places.fromUri(u)).filter(p => p !== e.path)
                if (!ps.length) return
                Helper.transfer(ps, e.path, d.proposedAction === Qt.MoveAction, null)
                d.acceptProposedAction()
            }
        }
    }
}
