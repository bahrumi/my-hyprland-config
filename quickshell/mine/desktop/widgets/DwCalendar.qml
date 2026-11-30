// Widget de calendario. 2x2/3x2: o mes inteiro (setas trocam o mes; clique no titulo volta para hoje);
// 2x1: a semana atual; 1x1: o dia de hoje bem grande. Opcoes: semana comeca no domingo ou segunda,
// fins de semana destacados, numero da semana (ISO).
// Uma composicao so: 1x1 e a Folha (dia da semana, dia grande e mes); os maiores sao a Serena (CalmCalendar).
import Quickshell
import QtQuick
import "dwparts.js" as U
import qs.config
import qs.desktop
import qs.ui

Item {
    id: w
    property int cols: 2
    property int rows: 2
    property var opts: ({})
    property color fg: Theme.text
    property color dim: Theme.muted
    property color ac: Theme.accent
    property color ac2: Theme.tertiary            // cor companheira (o DeskView passa a do tom escolhido)
    property color cont: Theme.primaryContainer
    property color contInk: Theme.primaryContainerInk
    property bool bare: false
    property var comp: ({})                       // composicao vinda do cartao (caixas internas, selos, destaque, raio)
    function o(k) { return DeskState.opt({ type: "calendar", opts: w.opts }, k) }
    SystemClock { id: clk; precision: SystemClock.Minutes }
    readonly property date today: clk.date
    property int shift: 0
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => w.shift += e.angleDelta.y > 0 ? -1 : 1 }   // roda: troca de mes
    readonly property date month: new Date(today.getFullYear(), today.getMonth() + shift, 1)
    readonly property var loc: Qt.locale("pt_BR")
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
    readonly property int ws: o("weekStart")
    readonly property var wd: { const n = ["D", "S", "T", "Q", "Q", "S", "S"]; return n.slice(ws).concat(n.slice(0, ws)) }
    function weekend(d) { return d.getDay() === 0 || d.getDay() === 6 }
    function isoWeek(d) { const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())); const day = t.getUTCDay() || 7; t.setUTCDate(t.getUTCDate() + 4 - day); const y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1)); return Math.ceil(((t - y0) / 86400000 + 1) / 7) }
    function dayCol(d, inMonth) { const base = w.o("weekends") && weekend(d) ? Qt.tint(w.fg, Qt.rgba(w.ac2.r, w.ac2.g, w.ac2.b, 0.7)) : w.fg; return inMonth ? base : Qt.rgba(base.r, base.g, base.b, 0.35) }

    // ---- composicao ----
    // uma composicao so: a Folha no 1x1 e a Serena (mes) nos maiores
    readonly property string lk: cols === 1 && rows === 1 ? "tearoff" : "calm"
    readonly property real pad: -1
    readonly property real cardR: comp.radius !== undefined ? comp.radius : 20
    readonly property color acc: comp.accent !== undefined ? comp.accent : ac
    readonly property color accInk: U.inkOn(acc)


    Loader {
        anchors.fill: parent
        sourceComponent: w.lk === "tearoff" ? tearC : calmC
    }

    // folha: o dia da semana pequeno na cor de destaque (o unico ponto de cor), o dia grande e o mes embaixo, centrados.
    // Antes era uma faixa cheia na cor de destaque: num cartao de 128 px ela pesava mais que o proprio dia.
    Component {
        id: tearC
        Item {
            id: tr
            readonly property real u: Math.max(0.6, Math.min(1.6, Math.min(width / 100, height / 100)))
            readonly property string wday: w.today.toLocaleDateString(w.loc, "dddd").split("-")[0]
            Column {
                anchors.centerIn: parent
                spacing: Math.round(2 * tr.u)
                UiText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tr.wday.toUpperCase(); color: w.acc
                    font.pixelSize: Math.round(12 * tr.u); font.weight: Font.Bold; font.letterSpacing: 1.2
                }
                UiText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: w.today.getDate(); color: w.fg
                    font.family: Theme.fontTitle; font.pixelSize: Math.round(52 * tr.u); font.weight: Font.Medium; font.features: { "tnum": 1 }
                    lineHeight: 0.92
                }
                UiText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: w.today.toLocaleDateString(w.loc, "MMMM"); color: w.dim
                    font.pixelSize: Math.round(13 * tr.u); font.weight: Font.Medium
                }
            }
        }
    }




    Component { id: calmC; CalmCalendar { host: w } }
}
