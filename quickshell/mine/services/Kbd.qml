// Layout atual do teclado (hyprctl devices): o modulo "keyboard" da barra e a tela de bloqueio leem daqui.
// Kbd.use()/release() enquanto alguem mostra o layout; a leitura roda ao ligar e a cada troca (evento activelayout).
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

Singleton {
    id: root
    property int users: 0
    function use() { users++ }
    function release() { users = Math.max(0, users - 1) }
    property string layout: ""      // nome completo, ex.: "Portuguese (Brazil)"
    // sigla curta para mostrar (BR, US, US-intl; outros: 3 primeiras letras)
    function code(n: string): string {
        const m = { "Portuguese (Brazil)": "BR", "English (US)": "US", "English (intl., with AltGr dead keys)": "US-intl" }
        return m[n] ?? n.slice(0, 3).toUpperCase()
    }
    function refresh() { dev.running = false; dev.running = true }
    onUsersChanged: if (users > 0) refresh()
    Process {
        id: dev
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { const k = JSON.parse(text).keyboards; root.layout = (k.find(x => x.main) ?? k[0]).active_keymap || "" } catch (e) {} } }
    }
    Connections { target: Hyprland; enabled: root.users > 0; function onRawEvent(ev) { if (ev.name === "activelayout") root.refresh() } }
}
