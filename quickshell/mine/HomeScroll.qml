// Area rolavel (so com a roda do mouse) usada pelas abas do painel Inicio; os filhos entram numa coluna.
// Conteudo elastico: enquanto o vidro do painel estica (BarState.panelStretch, do FrameSdf), cada item se afasta da borda
// de onde o painel sai, proporcional a distancia ate ela (os de longe andam mais): os itens se separam e voltam a juntar
// na mesma mola, sem distorcer. So para o Inicio acoplado em cima ou embaixo (dos lados todos andariam igual).
import QtQuick

Flickable {
    id: f
    default property alias content: col.data
    property alias spacing: col.spacing
    contentHeight: col.implicitHeight + 8   // folga embaixo: o ultimo cartao nao encosta na borda
    readonly property string side: Settings.homeSide
    readonly property real spread: Settings.homeDocked && (side === "top" || side === "bottom") ? BarState.panelStretch : 0
    clip: spread < 0.002   // esticando: os itens podem passar um pouco da area rolavel (o vidro tambem passou)
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => { f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY - e.angleDelta.y)) }
    }
    property var wired: []
    function wire() {
        for (let i = 0; i < col.children.length; i++) {
            const c = col.children[i]
            if (f.wired.indexOf(c) >= 0 || c.transform === undefined) continue
            const t = Qt.createQmlObject("import QtQuick; Translate {}", c)
            // 80: o cabecalho do painel fica entre a borda e a coluna
            t.y = Qt.binding(() => f.spread <= 0 ? 0 : f.side === "top" ? (c.y + 80) * f.spread : -(col.height - c.y + 40) * f.spread)
            c.transform = [t]
            f.wired.push(c)
        }
    }
    Column { id: col; width: f.width; spacing: 10; onChildrenChanged: Qt.callLater(f.wire) }
    Component.onCompleted: Qt.callLater(wire)
}
