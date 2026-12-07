// Caminho clicavel (cada pasta e um botao) que vira campo de texto ao clicar no vazio ou com Ctrl+L.
// Caminho longo: as ultimas pastas ficam visiveis (o comeco rola para fora pela esquerda).
import QtQuick

Rectangle {
    id: pb
    property string path
    property bool editing: false
    signal go(string p)
    signal done
    implicitHeight: 38
    radius: 12
    color: "transparent"
    Frost { anchors.fill: parent; visible: !pb.editing; radius: 12; sheen: 0.4; liquidRadius: height / 2; liquidShadow: 10 }

    readonly property var crumbs: {
        if (path === "trash:") return [{ name: "Lixeira", path: "trash:", icon: "trash" }]
        const h = Places.home
        const out = []
        let rest
        if (path === h || path.startsWith(h + "/")) { out.push({ name: "Pasta pessoal", path: h, icon: "home" }); rest = path.substring(h.length) }
        else { out.push({ name: "", path: "/", icon: "monitor" }); rest = path }
        let acc = out[0].path === "/" ? "" : h
        for (const s of rest.split("/").filter(x => x !== "")) { acc += "/" + s; out.push({ name: s, path: acc, icon: "" }) }
        return out
    }
    function edit(): void { editing = true; field.text = path === "trash:" ? "trash:" : path.replace(Places.home, "~"); field.selectAll(); field.forceActiveFocus() }
    function finish(ok: bool): void {
        if (!editing) return
        editing = false
        if (ok) {
            let t = field.text.trim()
            if (t.startsWith("~")) t = Places.home + t.substring(1)
            if (t.startsWith("file://")) t = Places.fromUri(t)
            if (t.length > 1) t = t.replace(/\/+$/, "")
            if (t !== "") pb.go(t)
        }
        pb.done()
    }

    MouseArea { anchors.fill: parent; visible: !pb.editing; onClicked: pb.edit() }
    Flickable {
        id: fl
        visible: !pb.editing
        anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
        contentWidth: row.width
        contentX: Math.max(0, contentWidth - width)
        interactive: false
        clip: true
        Row {
            id: row
            height: fl.height
            Repeater {
                model: pb.crumbs
                delegate: Row {
                    id: cr
                    required property var modelData
                    required property int index
                    readonly property bool last: index === pb.crumbs.length - 1
                    height: parent.height
                    Glyph { visible: cr.index > 0; anchors.verticalCenter: parent.verticalCenter; name: "chevRight"; size: 14; color: Theme.muted; width: 16 }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 26
                        width: inner.width + 14
                        radius: Theme.radius - 3
                        color: cm.containsMouse ? Theme.fillHi : "transparent"
                        Row {
                            id: inner
                            anchors.centerIn: parent
                            spacing: 5
                            Glyph { visible: cr.modelData.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: cr.modelData.icon; size: 15; color: Theme.accent }
                            Txt { visible: cr.modelData.name !== ""; anchors.verticalCenter: parent.verticalCenter; text: cr.modelData.name; font.weight: cr.last ? Font.DemiBold : Font.Normal; color: cr.last ? Theme.text : Theme.muted }
                        }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: pb.go(cr.modelData.path) }
                    }
                }
            }
        }
    }
    Field {
        id: field
        visible: pb.editing
        anchors.fill: parent
        onAccepted: pb.finish(true)
        Keys.onEscapePressed: pb.finish(false)
        onActiveFocusChanged: if (!activeFocus) pb.finish(false)
    }
}
