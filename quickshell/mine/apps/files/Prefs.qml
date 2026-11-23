// Preferencias do app (todas as janelas): ~/.local/state/quickshell-mine/files.json. Poucas opcoes de proposito.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property alias view: ad.view          // grid | list | compact
    property alias sort: ad.sort          // name | time | size | type
    property alias rev: ad.rev
    property alias hidden: ad.hidden      // mostrar ocultos (Ctrl+H)
    property alias zoom: ad.zoom          // indice em sizes
    property alias side: ad.side          // barra lateral visivel
    property alias props: ad.props        // painel de propriedades aberto
    // modo e ordem lembrados por pasta (Dolphin); pasta nova usa a ultima escolha feita em qualquer pasta
    function forFolder(p: string): var {
        const f = (ad.folders || {})[p]
        return { view: f ? f.view : ad.view, sort: f ? f.sort : ad.sort, rev: f ? f.rev : ad.rev }
    }
    function remember(p: string, v: string, s: string, r: bool): void {
        const m = Object.assign({}, ad.folders || {})
        delete m[p]
        m[p] = { view: v, sort: s, rev: r }
        const ks = Object.keys(m)
        for (let i = 0; i < ks.length - 400; i++) delete m[ks[i]]   // as mais antigas saem
        ad.folders = m
        ad.view = v; ad.sort = s; ad.rev = r
    }
    readonly property var sizes: [48, 64, 96, 128, 192]   // icone da grade (Nautilus/DMS: 48 a 256, padrao 64 aqui pela janela menor)
    readonly property int icon: sizes[Math.max(0, Math.min(sizes.length - 1, zoom))]

    Timer { id: saveT; interval: 300; onTriggered: fv.writeAdapter() }
    FileView {
        id: fv
        path: Quickshell.env("HOME") + "/.local/state/quickshell-mine/files.json"
        printErrors: false
        onAdapterUpdated: saveT.restart()
        onLoadFailed: e => { if (e === FileViewError.FileNotFound) writeAdapter() }
        JsonAdapter {
            id: ad
            property string view: "grid"
            property string sort: "name"
            property bool rev: false
            property bool hidden: false
            property int zoom: 1
            property bool side: true
            property bool props: false
            property var folders: ({})
        }
    }
}
