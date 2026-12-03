// Estado do seletor de area (RegionSelector.qml): congela a tela (grim) e abre o seletor com uma acao escolhida.
// Acoes: copy, ocr, translate, annotate, lens, record. As que mexem na imagem rodam scripts/capture.py.
// IPC: qs -c mine ipc call region open copy | ocr | translate | annotate | lens | record
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.config

Singleton {
    id: root
    property bool open: false
    property string action: "copy"
    property string shape: "rect"          // rect | circle
    property string frozen: ""             // caminho da tela congelada (pronta)
    property string monitor: ""
    property bool waitingForGrab: false
    property string busy: ""
    property string lastMsg: ""
    property string lastText: ""
    property string lastAction: ""
    readonly property string file: Quickshell.env("HOME") + "/.cache/quickshell-mine/frozen.png"
    readonly property string script: Quickshell.shellPath("scripts/capture.py")
    readonly property var actions: [
        { id: "copy", label: "Copiar", icon: "frame", hint: "Copia e salva (pasta em Ferramentas)" },
        { id: "ocr", label: "Texto", icon: "textBox", hint: "Copia o texto da área (OCR)" },
        { id: "translate", label: "Traduzir", icon: "earth", hint: "Lê o texto e copia a tradução (" + Settings.screenTranslationTarget + ")" },
        { id: "annotate", label: "Anotar", icon: "pencil", hint: "Abre no satty para desenhar e escrever" },
        { id: "lens", label: "Buscar", icon: "search", hint: "Busca por imagem (a imagem vai para o litterbox.catbox.moe e some em 1 h)" },
        { id: "record", label: "Gravar", icon: "monitor", hint: "Grava a área escolhida" }
    ]

    function start(a) {
        if (a === "record" && Recorder.active) { Recorder.stop(); return }   // chamar de novo para a gravacao
        if (open || grab.running || proc.running) return
        action = a || "copy"
        Settings.launcherOpen = false; Settings.homeOpen = false; Settings.wpPickerOpen = false
        monitor = Hyprland.focusedMonitor?.name || Quickshell.screens[0]?.name || ""
        if (!monitor) { lastMsg = "Nenhum monitor disponível"; return }
        waitingForGrab = true
        Hyprland.refreshToplevels()
        frozen = ""
        grab.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && sleep 0.15 && exec grim -o "$2" "$1"', "sh", file, monitor]
        grab.running = true
    }
    Process {
        id: grab
        onExited: code => {
            if (!root.waitingForGrab) return
            root.waitingForGrab = false
            if (code !== 0 || !Quickshell.screens.some(s => s.name === root.monitor)) {
                root.lastMsg = "Não foi possível capturar o monitor"
                return
            }
            root.frozen = root.file
            root.open = true
        }
    }
    function close() { waitingForGrab = false; open = false }
    // executa a acao na area (coordenadas da tela congelada)
    function run(x, y, w, h, logicalWidth, logicalHeight) {
        open = false
        if (action === "record") {
            const m = Hyprland.monitors.values.find(output => output.name === monitor)
            if (!m) { lastMsg = "O monitor foi desconectado"; return }
            const g = Math.round(x + m.x) + "," + Math.round(y + m.y) + " " + Math.round(w / 2) * 2 + "x" + Math.round(h / 2) * 2   // par: yuv420p exige
            Qt.callLater(() => Recorder.start(g))
            return
        }
        busy = action
        lastAction = action
        proc.command = ["python3", script, action, frozen, String(x), String(y), String(w), String(h),
            shape, String(logicalWidth), String(logicalHeight)]
        proc.running = true
    }
    Process {
        id: proc
        environment: ({ QS_SHOTDIR: Xdg.resolve(Settings.shotDir), QS_SEARCHURL: Settings.imageSearchUrl, QS_TRANSTO: Settings.screenTranslationTarget })
        stdout: StdioCollector { id: out }
        onExited: {
            root.busy = ""
            try { const r = JSON.parse(out.text); root.lastMsg = r.msg; root.lastText = r.text ?? ""; SystemGuard.sound(r.ok ? (root.lastAction === "copy" ? "shot" : "") : "error") } catch (e) { root.lastMsg = "Falhou" }
        }
    }
    IpcHandler {
        target: "region"
        function open(action: string): void { root.start(action) }
        function close(): void { root.close() }
        function last(): string { return root.lastMsg + (root.lastText ? " :: " + root.lastText.slice(0, 200) : "") }
    }
}
