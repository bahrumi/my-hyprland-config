// Estado de execucao das barras (nao e salvo): progresso de mostrar/esconder de cada uma (0..1).
pragma Singleton

import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.ui

Singleton {
    id: bs
    property var p: ({})

    // ---- detalhes ao passar o mouse nos modulos (BarPopup.qml) ----
    // pop = { kind, opts, side, rect: {x, y, w, h} na tela }; aparece depois de um tempo parado em cima e some ao sair
    // (a menos que o mouse va para o proprio cartao)
    property var pop: null
    // tela da barra onde o mouse esta (o cartao nasce nessa tela; pedidos sem "screen" usam esta)
    property var hoverScreen: null
    property var popPending: null
    property bool popHover: false
    Timer { id: popShowT; interval: Settings.barPopupDelay; onTriggered: bs.pop = bs.popPending }
    property double lastClose: 0   // quando a ultima dica/cartao fechou: dicas vizinhas logo em seguida aparecem sem atraso
    Timer { id: popHideT; interval: 260; onTriggered: if (!bs.popHover) { bs.lastClose = Date.now(); bs.pop = null } }
    function popEnter(p) {
        if (p.kind === "tip" ? !Settings.barTips : !Settings.barPopups) return
        popPending = p; popHideT.stop()
        if (pop) pop = p      // ja aberto: troca na hora (passar de um modulo para o outro)
        else if (p.kind === "tip" && Date.now() - lastClose < 600) { popShowT.stop(); pop = p }   // so a primeira dica espera
        else popShowT.restart()
    }
    // menus abertos por clique (bandeja, estilo do modulo): continuam abertos ate o mouse entrar e sair do cartao, ou 3 s sem entrar
    Timer { id: popKeepT; interval: 3000; onTriggered: if (!bs.popHover) bs.pop = null }
    function popKeep() { popShowT.stop(); popHideT.stop(); popKeepT.restart() }
    function popLeave() { popShowT.stop(); popHideT.restart() }
    onPopHoverChanged: { if (!popHover) popHideT.restart(); else { popHideT.stop(); popKeepT.stop() } }
    // dica de texto (kind "tip"): qualquer modulo/botao chama tipEnter(texto, lado, retangulo na tela) ao passar o mouse e popLeave() ao sair
    function tipEnter(text, side, rect, screen) {
        if (!text) return
        popEnter({ kind: "tip", text: text, side: side, rect: rect, screen: screen ?? null, opts: ({}) })
    }
    // mostrar / esconder todas as barras (IPC "bar"; nao e salvo)
    property bool barsOpen: true
    // Super segurado (IPC "bar superdown" / "bar superup", ligados a uma tecla no Hyprland): depois de Settings.superDelay revela as barras
    // escondidas e os workspaces mostram numeros. A trava de 20 s evita ficar preso se o "superup" nunca chegar.
    property bool superHeld: false
    property bool superDown: false
    function superSet(on) {
        superHeld = on
        if (on) { superT.restart(); superSafe.restart() } else { superT.stop(); superSafe.stop(); superDown = false }
    }
    Timer { id: superT; interval: Math.max(0, Settings.superDelay); onTriggered: bs.superDown = bs.superHeld }
    Timer { id: superSafe; interval: 20000; onTriggered: bs.superSet(false) }
    // mouse encostado na borda de cada lado (faixa fina, ver EdgeReveal em shell.qml): revela a barra escondida daquele lado
    property var edgeHover: ({ top: false, right: false, bottom: false, left: false })
    function setEdge(side, on) {
        if (edgeHover[side] === on) return
        const c = Object.assign({}, edgeHover); c[side] = on; edgeHover = c
    }
    // barras com "fit" (largura do conteudo, ex.: o dock): comprimento que os modulos pedem, por indice da barra
    property var fitLen: ({})
    function setFit(i, v) {
        if (Math.abs((fitLen[i] ?? -1) - v) < 0.5) return
        const m = Object.assign({}, fitLen); m[i] = v; fitLen = m
    }

    // progresso do seletor de wallpaper (0..1), animado com a mesma curva/duracao das barras
    // paineis acoplados (seletor de wallpaper, launcher e Inicio) nao dividem a moldura: um espera o outro terminar de recolher (sem corte seco)
    // o painel so comeca a andar um quadro depois de ficar visivel na janela da moldura (o primeiro quadro com o conteudo a mostra
    // e o mais caro e caia no comeco do movimento, onde ele e mais rapido). O proprio painel abre o portao
    property bool pickerGate: false
    property bool homeGate: false
    property bool leftGate: false
    readonly property bool pickerDockedAll: Settings.wpPickerDocked
    readonly property bool launcherDockedAll: Settings.launcherDocked
    readonly property bool homeDockedAll: Settings.homeDocked
    readonly property bool leftDockedAll: Settings.leftDocked
    readonly property real pickerRaw: Settings.wpPickerOpen && pickerGate && !(pickerDockedAll && ((launcherDockedAll && launcherProg > 0.02) || (homeDockedAll && homeProg > 0.02) || (leftDockedAll && leftProg > 0.02))) ? 1 : 0
    readonly property Glide pickerGlide: Glide { to: bs.pickerRaw; use: "picker" }
    readonly property real pickerProg: pickerGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    // progresso do launcher (0..1) e profundidade do conteudo dele (o Launcher.qml atualiza; a moldura acopla)
    readonly property real launcherRaw: Settings.launcherOpen && !(launcherDockedAll && ((pickerDockedAll && pickerProg > 0.02) || (homeDockedAll && homeProg > 0.02) || (leftDockedAll && leftProg > 0.02))) ? 1 : 0
    readonly property Glide launcherGlide: Glide { to: bs.launcherRaw; use: "launcher" }
    readonly property real launcherProg: launcherGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    property real launcherDepth: 64
    // painel Inicio: tamanho fixo do conteudo e progresso
    readonly property real homeW: 700
    // altura: a aba Inicio cabe inteira (cada slider de volume/microfone ligado soma ~40)
    readonly property real homeH: 580 + (Settings.homeSliderVol ? 56 : 0) + (Settings.homeSliderMic ? 40 : 0)
    readonly property real homeRaw: Settings.homeOpen && homeGate && !(homeDockedAll && ((pickerDockedAll && pickerProg > 0.02) || (launcherDockedAll && launcherProg > 0.02) || (leftDockedAll && leftProg > 0.02))) ? 1 : 0
    readonly property Glide homeGlide: Glide { to: bs.homeRaw; use: "home" }
    readonly property real homeProg: homeGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    // barra lateral esquerda (IA, tradutor): acoplada na borda esquerda, como o Inicio
    property bool leftWide: false
    property real leftW: leftWide ? 760 : 520
    property real panelTip: 0   // quanto a ponta do vidro do painel acoplado passou do lugar agora, em px (FrameSdf): o conteudo vai junto
    Behavior on leftW { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    readonly property real leftH: 680
    readonly property real leftRaw: Settings.leftOpen && leftGate && !(leftDockedAll && ((pickerDockedAll && pickerProg > 0.02) || (launcherDockedAll && launcherProg > 0.02) || (homeDockedAll && homeProg > 0.02))) ? 1 : 0
    readonly property Glide leftGlide: Glide { to: bs.leftRaw; use: "home" }
    readonly property real leftProg: leftGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    // notificacoes: quantidade de cartoes (a moldura cresce ate o bloco), progresso e comprimento do bloco ao longo da borda (animados)
    property int notifCount: 0
    property int notifLive: 0   // notificacoes ainda na tela (mesmo se a ilha dinamica mostra no lugar dos cartoes)
    readonly property real notifRaw: notifCount > 0 ? 1 : 0
    readonly property Glide notifGlide: Glide { to: bs.notifRaw; use: "notifications" }
    readonly property real notifProg: notifGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    property real notifLen: 0
    // indicador de volume (OSD): progresso; tamanho fixo do conteudo (comprimento ao longo da borda x profundidade)
    readonly property real osdRaw: Osd.showing && !Settings.islandOsd ? 1 : 0
    readonly property Glide osdGlide: Glide { to: bs.osdRaw; use: "osd" }
    readonly property real osdProg: osdGlide.value   // no compasso da tela (FrameClock), nao no relogio do Qt
    readonly property real osdDepth: 46
    function osdLen(vertical: bool): real { return vertical ? 210 : 300 }
    property real notifDepth: 0
    function set(i: int, v: real): void {
        const c = Object.assign({}, p)
        c[i] = v
        p = c
    }
}
