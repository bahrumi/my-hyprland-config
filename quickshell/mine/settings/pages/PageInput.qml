// Pagina "Mouse e teclado" (kit Set*): mouse e teclado (opcoes do Hyprland, HyprConf.qml). Cursor, icones e fontes do sistema
// moram em Fontes, icones e cursor (PageFonts.qml).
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
    }

    // ---- teclado ----
    SetSection {
        title: "Teclado"; icon: "keyboard"
        subtitle: "Layout, troca de layout e repetição das teclas (opções do Hyprland)"
        SetHypr { keys: ["input:kb_layout", "input:kb_options", "input:numlock_by_default"] }
    }

    // ---- apps padrao e webapps moram em Aplicativos ----
    SetSection {
        title: "Aplicativos"; icon: "apps"
        SetRow { icon: "apps"; label: "Aplicativos padrão e webapps"; description: "Ficam na página Aplicativos"; link: true; onClicked: Settings.settingsPage = "apps" }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Foco do mouse, variantes de layout e repetição das teclas"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Foco que segue o mouse, colar com o botão do meio, variantes do layout e repetição das teclas"
            SetGroup { label: "Mouse"
                SetHypr { sub: true; keys: ["input:follow_mouse", "misc:middle_click_paste", "cursor:inactive_timeout"] }
            }
            SetGroup { label: "Teclado"
                SetHypr { sub: true; keys: ["input:kb_variant", "input:repeat_delay", "input:repeat_rate"] }
            }
        }
    }
}
