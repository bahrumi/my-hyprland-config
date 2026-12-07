// Pagina "Bloqueio" (kit Set*): a tela de bloqueio (previa, fundo, relogio, senha e seguranca, animacao) e o wallpaper dela.
// Veio de Energia e sessao (Tela de bloqueio) e de Wallpaper (Tela de bloqueio).
import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Bloqueio"
    subtitle: "A tela de bloqueio, o relógio e a senha"

    // ---- tela de bloqueio ----
    SetSection {
        title: "Tela de bloqueio"; icon: "lock"
        subtitle: "A senha é verificada pelo sistema, como no login"
        SetRow {
            icon: "eye"; label: "Prévia"; description: "Veja a tela sem bloquear de verdade"
            UiButton { icon: "eye"; text: "Prévia"; kind: "accent"; onClicked: { Settings.settingsOpen = false; Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "lockpreview", "toggle"]) } }
            UiButton { icon: "lock"; text: "Bloquear agora"; onClicked: { Settings.settingsOpen = false; Power.lock() } }
        }
        SetSlider { icon: "blur"; label: "Desfoque do fundo"; from: 0; to: 100; unit: " %"; value: Settings.lockBlur; onMoved: v => Settings.lockBlur = Math.round(v) }
        SetSlider { icon: "night"; label: "Escurecer o fundo"; from: 0; to: 80; unit: " %"; value: Settings.lockDim; onMoved: v => Settings.lockDim = Math.round(v) }
        SetChoice {
            icon: "clock"; label: "Estilo do relógio"
            options: [["big", "Grande"], ["analog", "Flor"], ["digital", "Digital"], ["daily", "Diário"], ["pixel", "Pixel"]]
            value: Settings.lockClock; onPicked: v => Settings.lockClock = v
        }
        SetExpander {
            icon: "clockDigital"; label: "Relógio e música"; description: "Posição, segundos e controles de música"
            summary: [Settings.lockClockPos === "top" ? "No topo" : "No centro", Settings.lockSeconds ? "segundos" : "", Settings.lockMedia ? "música" : ""].filter(s => s).join(" · ")
            SetChoice { sub: true; label: "Posição"; options: [["top", "No topo", "arrowUp"], ["center", "No centro", "alignCenter"]]; value: Settings.lockClockPos; onPicked: v => Settings.lockClockPos = v }
            SetRow { sub: true; label: "Relógio com segundos"; checked: Settings.lockSeconds; onToggled: on => Settings.lockSeconds = on }
            SetRow { sub: true; label: "Mostrar a música tocando"; description: "Com anterior, pausar e próxima"; checked: Settings.lockMedia; onToggled: on => Settings.lockMedia = on }
        }
        SetExpander {
            icon: "shield"; label: "Senha e segurança"; description: "Caracteres, chaveiro e botões de energia"
            summary: [Settings.lockChars === "shapes" ? "Formas" : "Bolinhas", Settings.lockOnLogin ? "senha ao ligar" : "", Settings.lockKeyring ? "chaveiro" : "", Settings.lockRequirePw ? "senha para desligar" : ""].filter(s => s).join(" · ")
            SetChoice { sub: true; label: "Ao digitar a senha"; options: [["dots", "Bolinhas"], ["shapes", "Formas"]]; value: Settings.lockChars; onPicked: v => Settings.lockChars = v }
            SetRow { sub: true; label: "Pedir a senha ao entrar"; description: "Bloqueia a tela assim que a sessão começa (útil com login automático)"; checked: Settings.lockOnLogin; onToggled: on => Settings.lockOnLogin = on }
            SetRow { sub: true; label: "Destravar o chaveiro junto"; description: "Usa a mesma senha para abrir o gnome-keyring (precisa do arquivo /etc/pam.d/mine-lock)"; checked: Settings.lockKeyring; onToggled: on => Settings.lockKeyring = on }
            SetRow { sub: true; label: "Botões de energia no bloqueio"; description: "Desligado: é preciso desbloquear antes de desligar"; checked: Settings.lockPower; onToggled: on => Settings.lockPower = on }
            SetRow { sub: true; label: "Pedir a senha para desligar"; description: "Desligar e reiniciar só depois da senha certa"; checked: Settings.lockRequirePw; onToggled: on => Settings.lockRequirePw = on }
        }
        SetExpander {
            icon: "animation"; label: "Animação de entrada"
            lazy: Component { SetBlock { sub: true; AnimPicker { target: "lock"; width: parent.width } } }
        }
    }

    // ---- tela de bloqueio ----
    SetSection {
        title: "Wallpaper"
        icon: "lock"
        SetRow {
            icon: "lock"; label: "Wallpaper do bloqueio"
            description: Settings.lockWallpaper ? Settings.lockWallpaper.split("/").pop() : "Usa o mesmo da área de trabalho"
            canReset: Settings.lockWallpaper !== ""
            onReset: Settings.lockWallpaper = ""
            UiButton { icon: "eye"; text: "Prévia"; kind: "ghost"; onClicked: Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "lockpreview", "toggle"]) }
            UiButton { icon: "folderOpen"; text: "Escolher imagem"; onClicked: Pick.image("Wallpaper da tela de bloqueio", p => Settings.lockWallpaper = p) }
        }
    }
}
