// Widget de midia (MPRIS): dados do player (capa, titulo, progresso, letra sincronizada do Lyrics.qml); o desenho e o
// CalmMedia (1x1: capa com o botao de tocar; 2x1/3x1: capa ao lado das informacoes; 2x2/3x2: capa em cima, + letra).
import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import "dwparts.js" as U
import qs.config
import qs.desktop
import qs.services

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
    property var comp: ({})                       // composicao vinda do cartao (caixas internas, selos, destaque, raio)
    function o(k) { return DeskState.opt({ type: "media", opts: w.opts }, k) }
    readonly property bool lyr: o("lyrics")
    onLyrChanged: lyr ? Lyrics.use() : Lyrics.release()
    Component.onCompleted: if (lyr) Lyrics.use()
    Component.onDestruction: if (lyr) Lyrics.release()

    // "so o player ativo": sem nada tocando o widget mostra "Nada tocando" (em vez do ultimo player pausado)
    readonly property var p: o("onlyActive") ? Players.playingNow : (Players.playingNow ?? Players.pick(-1))
    readonly property string art: p ? (p.trackArtUrl ?? "") : ""
    readonly property real prog: p && p.length > 0 ? Math.max(0, Math.min(1, p.position / p.length)) : 0
    Timer { interval: 1000; repeat: true; running: w.visible && !!w.p && w.p.isPlaying; onTriggered: if (w.p) w.p.positionChanged() }
    // uma composicao so: a Serena (CalmMedia), que tambem mostra "Nada tocando"
    readonly property bool tiny: cols === 1 && rows === 1
    readonly property real pad: -1
    readonly property real u: Math.max(0.75, Math.min(1.25, Math.min(width / DeskState.pxW(cols), height / DeskState.pxH(rows))))
    readonly property color acc: w.comp.accent !== undefined ? w.comp.accent : w.ac
    CalmMedia { anchors.fill: parent; host: w }
    readonly property string artist: p ? (p.trackArtist || p.identity || "") : ""
    readonly property string title: p ? (p.trackTitle || "") : ""
    readonly property string lyrLine: w.lyr && Lyrics.index >= 0 && !Lyrics.plain ? "♪ " + Lyrics.lines[Lyrics.index].text : ""
}
