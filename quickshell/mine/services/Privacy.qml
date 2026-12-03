// Quem esta usando o microfone ou compartilhando a tela (nos do PipeWire): o modulo "privacy" da barra e o cartao dele leem daqui.
// O cava, o proprio shell e os medidores de volume nao contam. So existe quando algum deles pede (singleton criado no primeiro uso).
pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

Singleton {
    id: root
    readonly property var streams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioInStream || n.type === PwNodeType.VideoSource)
    PwObjectTracker { objects: root.streams }
    readonly property var skip: /cava|quickshell|pavucontrol|peak|monitor/i
    function appOf(n) { const p = n.properties || {}; return p["application.name"] || p["node.name"] || n.name || "" }
    // tudo que esta em uso (microfone e imagem), sem os que nao contam
    readonly property var all: streams.filter(n => !skip.test(appOf(n)))
    readonly property var mic: streams.filter(n => n.type === PwNodeType.AudioInStream && !skip.test(appOf(n)))
    readonly property var share: streams.filter(n => n.type === PwNodeType.VideoSource && /xdpw|portal|screen|cast/i.test(appOf(n) + " " + (n.description || "")))
    readonly property bool active: mic.length > 0 || share.length > 0
}
