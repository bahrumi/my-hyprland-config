// Preferencias do app (todas as janelas): ~/.local/state/quickshell-mine/files.json. Poucas opcoes de proposito.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property alias view: ad.view          // grid | list
    property alias sort: ad.sort          // name | time | size | type
    property alias rev: ad.rev
    property alias hidden: ad.hidden      // mostrar ocultos (Ctrl+H)
    property alias zoom: ad.zoom          // indice em sizes
    property alias side: ad.side          // barra lateral visivel
    property alias props: ad.props        // painel de propriedades aberto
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
        }
    }
}
