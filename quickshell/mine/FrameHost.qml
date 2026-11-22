// Ponte entre os paineis acoplados (Inicio, painel esquerdo, seletor de wallpaper, avisos) e a janela da moldura (shell.qml).
// Os paineis vivem dentro dela: o vidro (FrameSdf) e o conteudo saem no mesmo quadro. Em janela propria o conteudo ficava
// um quadro atras do vidro (cada janela do Qt sincroniza num momento do quadro; medido a 60 qps: escorregava ate 16 px e se
// ajeitava = o tremor) e cada janela custava ~12 MB (contexto GL proprio no NVIDIA).
// Cada painel registra seu Item (add/remove) com: focusMode (0 nenhum, 1 sob demanda, 2 exclusivo) e inputRegion (Region que pega o mouse).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    property Item layer: null          // camada dos paineis na janela da moldura (acima do vidro)
    property var panels: []
    function add(p) { panels = panels.concat([p]) }
    function remove(p) { panels = panels.filter(x => x !== p) }
    readonly property int focusMode: panels.reduce((m, p) => Math.max(m, p.focusMode || 0), 0)
    readonly property var regions: panels.map(p => p.inputRegion).filter(r => !!r)
}
