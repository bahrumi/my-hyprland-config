// Pagina "Mouse e teclado" (kit Set*): mouse e teclado (opcoes do Hyprland, HyprConf.qml). Cursor, icones e fontes do sistema
// moram em Tema e cores (PageTheme.qml), junto com o resto da aparencia.
import Quickshell
import QtQuick
import qs.config
import qs.settings

SetPage {
    id: page
    title: "Mouse e teclado"
    subtitle: "Velocidade do mouse, layout e repetição do teclado"
    Component.onCompleted: if (!page.indexOnly) HyprConf.refresh()   // mostra os valores atuais do Hyprland

    // ---- mouse ----
    SetSection {
        title: "Mouse"; icon: "mouse"
        subtitle: "Velocidade, aceleração e rolagem (opções do Hyprland)"
        SetHypr { keys: ["input:sensitivity", "input:accel_profile", "input:natural_scroll", "input:left_handed"] }
        SetExpander {
            icon: "tune"; label: "Avançado"; description: "Foco que segue o mouse, aceleração bruta, colar com o botão do meio e esconder o cursor parado"
            SetHypr { sub: true; keys: ["input:follow_mouse", "input:force_no_accel", "misc:middle_click_paste", "cursor:inactive_timeout"] }
        }
    }

    // ---- teclado ----
    SetSection {
        title: "Teclado"; icon: "keyboard"
        subtitle: "Layout, troca de layout e repetição das teclas (opções do Hyprland)"
        SetHypr { keys: ["input:kb_layout", "input:kb_options", "input:numlock_by_default"] }
        SetExpander {
            icon: "tune"; label: "Avançado"; description: "Variantes do layout (por exemplo ,intl para acentos) e velocidade de repetição das teclas"
            SetHypr { sub: true; keys: ["input:kb_variant", "input:repeat_delay", "input:repeat_rate"] }
        }
    }

    // ---- aparencia: cursor, icones e fontes do sistema moram em Tema e cores ----
    SetSection {
        title: "Cursor, ícones e fontes"; icon: "palette"
        SetRow { icon: "cursorMove"; label: "Cursor, ícones e fontes do sistema"; description: "Ficam em Tema e cores, junto com o resto da aparência"; link: true; onClicked: { Settings.settingsReveal = "Cursor"; Settings.settingsPage = "theme" } }
    }

    // ---- apps padrao e webapps moram em Aplicativos ----
    SetSection {
        title: "Aplicativos"; icon: "apps"
        SetRow { icon: "apps"; label: "Aplicativos padrão e webapps"; description: "Ficam na página Aplicativos"; link: true; onClicked: Settings.settingsPage = "apps" }
    }
}
