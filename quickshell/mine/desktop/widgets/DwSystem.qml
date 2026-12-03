// Widget de sistema (dados do SysInfo.qml): metricas basicas (CPU, RAM, disco), quentes (CPU, temperatura, GPU) ou
// todas, em blocos (uma celula da grade por medida). 1x1: so a primeira metrica.
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import qs.config
import qs.desktop
import qs.services
import qs.ui

Item {
    id: w
    property int cols: 2
    property int rows: 1
    property var opts: ({})
    property color fg: Theme.text
    property color dim: Theme.muted
    property color ac: Theme.accent
    property color ac2: Theme.tertiary            // cor companheira (o DeskView passa a do tom escolhido)
    property color cont: Theme.primaryContainer
    property color contInk: Theme.primaryContainerInk
    property bool bare: false
    property string wid: ""
    property var comp: ({})                       // composicao vinda do cartao (caixas internas, selos, destaque)
    function o(k) { return DeskState.opt({ type: "system", opts: w.opts }, k) }
    // so mede enquanto o widget esta visivel
    property bool using: false
    onVisibleChanged: syncUse()
    Component.onCompleted: syncUse()
    Component.onDestruction: if (using) SysInfo.release()
    function syncUse() { if (visible && !using) { using = true; SysInfo.use() } else if (!visible && using) { using = false; SysInfo.release() } }

    readonly property var all: ({
        cpu: { label: "CPU", icon: "chip", v: SysInfo.cpu, t: Math.round(SysInfo.cpu * 100) + "%" },
        mem: { label: "RAM", icon: "memory", v: SysInfo.mem, t: Math.round(SysInfo.mem * 100) + "%" },
        disk: { label: "Disco", icon: "disk", v: SysInfo.disk, t: Math.round(SysInfo.disk * 100) + "%" },
        temp: { label: "Temp.", icon: "temperature", v: SysInfo.temp !== null ? Math.min(1, SysInfo.temp / 100) : 0, t: SysInfo.temp !== null ? SysInfo.temp + "°" : "—" },
        gpu: { label: "GPU", icon: "gpuCard", v: SysInfo.gpu, t: SysInfo.d.gpu ? Math.round(SysInfo.gpu * 100) + "%" : "—" },
        net: { label: "Rede", icon: "network", v: Math.min(1, (SysInfo.d.rx ?? 0) / 5e6), t: "↓" + SysInfo.bytes(SysInfo.d.rx ?? 0) + "/s" }
    })
    // bateria (so notebooks): nos tiles ela troca o disco
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: !!bat && bat.ready && bat.isLaptopBattery
    readonly property real batV: hasBat ? bat.percentage : 0
    readonly property var tileItems: {
        const out = []
        for (const k of w.keys) {
            let d = w.all[k], bat = false
            if (k === "disk" && hasBat) { bat = true; d = { label: "Bateria", icon: "battery", t: Math.round(batV * 100) + "%", v: batV } }
            const hot = w.o("warn") && k !== "net" && (bat ? d.v < 0.15 : d.v > 0.85)   // velocidade da rede nao e alerta
            out.push({ label: d.label, icon: d.icon, t: d.t, v: d.v, hot: hot })
        }
        return (cols === 1 && rows === 1) ? out.slice(0, 1) : out
    }
    readonly property bool vert: o("vertical") || rows > cols
    readonly property var keys: ({ basic: ["cpu", "mem", "disk"], hot: ["cpu", "temp", "gpu"], all: ["cpu", "mem", "gpu", "temp", "disk", "net"] })[o("metrics")]
    readonly property string look: "tiles"   // uma composicao so: os blocos

    // ---- blocos: uma celula da grade por medida (o DeskView desenha a face de cada uma com o fosco, via "cells") ----
    // Cada bloco: icone (num selo de vidro) e nome pequenos em cima, o numero e uma barra fina de uso embaixo. Uma cor so (a de destaque);
    // passou do limite, o numero e a barra ficam na cor de erro.
    readonly property real pad: look === "tiles" ? 0 : -1
    readonly property int tilesN: Math.max(1, tileItems.length)
    readonly property real tGap: DeskState.gap
    readonly property real tW: vert ? width : (width - (tilesN - 1) * tGap) / tilesN
    readonly property real tH: vert ? (height - (tilesN - 1) * tGap) / tilesN : height
    readonly property var cells: {
        if (look !== "tiles") return null
        const out = []
        for (let i = 0; i < tilesN; i++) out.push(Qt.rect(vert ? 0 : i * (tW + tGap), vert ? i * (tH + tGap) : 0, tW, tH))
        return out
    }
    Item {
        id: tl
        visible: w.look === "tiles"
        anchors.fill: parent
        HoverHandler { id: tlHover }
        Repeater {
            model: w.tileItems.length   // modelo estavel: com o array (refeito a cada segundo) o Repeater recriava tudo por segundo
            delegate: Item {
                id: tile
                readonly property var modelData: w.tileItems[index] ?? ({})
                required property int index
                readonly property rect r: w.cells && w.cells[index] ? w.cells[index] : Qt.rect(0, 0, 0, 0)
                x: r.x; y: r.y; width: r.width; height: r.height
                readonly property real u: Math.max(0.8, Math.min(1.2, Math.min(width, height) / 128))
                readonly property real p: Math.round(14 * u)
                readonly property color tone: modelData.hot ? Theme.role("error") : w.ac
                MouseArea { anchors.fill: parent; enabled: w.o("clickOpen"); cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: AppCmds.run("taskManager") }
                Row {
                    x: tile.p; y: tile.p
                    spacing: Math.round(6 * tile.u)
                    Rectangle {   // selo do icone: circulo de vidro tingido pelo destaque, com o fio de luz
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(26 * tile.u); height: width; radius: width / 2
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(tile.tone.r, tile.tone.g, tile.tone.b, 0.34) }
                            GradientStop { position: 1; color: Qt.rgba(tile.tone.r, tile.tone.g, tile.tone.b, 0.12) }
                        }
                        GlassRim { anchors.fill: parent; radius: parent.radius }
                        UiIcon { anchors.centerIn: parent; name: modelData.icon ?? ""; size: Math.round(14 * tile.u); color: tile.tone }
                    }
                    UiText { anchors.verticalCenter: parent.verticalCenter; text: modelData.label ?? ""; color: w.dim; font.pixelSize: Math.round(12 * tile.u); font.weight: Font.DemiBold }
                }
                // "↓1,7 KB/s": o numero grande e a unidade pequena ao lado
                readonly property int sp: (modelData.t ?? "").indexOf(" ")
                Row {
                    anchors { left: parent.left; leftMargin: tile.p; bottom: bar.top; bottomMargin: Math.round(8 * tile.u) }
                    width: tile.width - tile.p * 2
                    spacing: 3
                    UiText {
                        id: big
                        text: tile.sp > 0 ? modelData.t.slice(0, tile.sp) : (modelData.t ?? "")
                        color: modelData.hot ? Theme.role("error") : w.fg
                        font.pixelSize: Math.round(30 * tile.u); font.weight: Font.Medium; font.features: { "tnum": 1 }
                        width: Math.min(implicitWidth, parent.width); fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12
                    }
                    UiText {
                        visible: tile.sp > 0
                        anchors.baseline: big.baseline
                        text: tile.sp > 0 ? modelData.t.slice(tile.sp + 1) : ""
                        color: w.dim; font.pixelSize: Math.round(12 * tile.u); font.weight: Font.DemiBold
                    }
                }
                // barra de uso (repinta so quando o numero inteiro muda)
                Rectangle {
                    id: bar
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: tile.p }
                    height: 4; radius: 2
                    color: Qt.rgba(w.fg.r, w.fg.g, w.fg.b, 0.14)
                    Rectangle {
                        height: parent.height; radius: 2
                        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, Math.round((modelData.v ?? 0) * 100) / 100)))
                        color: tile.tone
                        Behavior on width { enabled: w.visible; NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
        // alca para virar entre horizontal e vertical (so aparece com o mouse em cima)
        Rectangle {
            anchors { right: parent.right; bottom: parent.bottom; margins: -4 }
            width: 24; height: 24; radius: 12
            color: Theme.card; border.width: 1; border.color: Theme.border
            opacity: (tlHover.hovered || fm.containsMouse) && w.wid !== "" && w.tileItems.length > 1 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            UiIcon { anchors.centerIn: parent; name: "refresh"; size: 13; color: Theme.text
                rotation: w.vert ? 90 : 0; Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutBack } } }
            MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: DeskState.setOpt(w.wid, "vertical", !o("vertical")) }
        }
    }
}
