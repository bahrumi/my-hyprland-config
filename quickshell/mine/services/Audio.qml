// Nomes e icones dos fluxos de audio do PipeWire, usados pelo painel Home e por Configuracoes > Som.
pragma Singleton

import Quickshell

Singleton {
    function appLabel(n) {
        const p = n.properties || {}
        const base = p["application.name"] || n.description || n.name || "App"
        return base + (p["media.name"] ? " • " + p["media.name"] : "")
    }
    function appIcon(n) {
        const p = n.properties || {}
        return Icons.path(p["application.icon-name"] || "", "") || Icons.app(p["application.process.binary"] || p["application.name"] || p["node.name"] || "")
    }
    function volIcon(a) { return !a || a.muted ? "volumeOff" : (a.volume > 0.66 ? "volume" : (a.volume > 0.25 ? "volumeMed" : "volumeLow")) }
}
