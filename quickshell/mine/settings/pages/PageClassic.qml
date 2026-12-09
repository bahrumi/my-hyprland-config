// Pagina "Janelas tradicionais" (kit Set*): janelas soltas com botoes (plugin minebars), barra de botoes, gelatina e lampada magica.
// So o que voce muda vira override (HyprConf.qml). Veio de Janelas.
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Janelas tradicionais"
    subtitle: "Janelas soltas como no Windows ou no macOS, com barra de botões, gelatina e lâmpada mágica"
    Component.onCompleted: if (!page.indexOnly) HyprConf.refresh()

    // ---- janelas tradicionais: soltas, barra so com botoes (plugin minebars), gelatina ----
    SetSection {
        title: "Janelas tradicionais"; icon: "appWindow"
        subtitle: "Soltas como no Windows ou no macOS, com encaixe nas bordas e botões de minimizar, maximizar e fechar"
        SetHypr { keys: ["mine:float_all"] }
        UiText {
            visible: !!HyprConf.value("mine:float_all") && (HyprSync.barsBusy || (HyprSync.barsMsg !== "" && HyprSync.barsMsg !== "carregado"))
            width: parent.width
            wrapMode: Text.Wrap
            color: Theme.muted; font.pixelSize: 12
            readonly property var why: ({
                "sem compilador": "falta o compilador: instale os pacotes base-devel (sudo pacman -S --needed base-devel).",
                "sem cabecalhos": "faltam os arquivos de desenvolvimento do Hyprland, que vêm no pacote hyprland.",
                "cabecalhos incompativeis": "os cabeçalhos disponíveis diferem da sessão. A versão anterior pode continuar em uso.",
                "versao diferente": "o Hyprland foi atualizado e a sessão ainda roda o antigo. Eles voltam no próximo login.",
                "compilacao falhou": "a compilação do plugin falhou. Log em ~/.local/share/quickshell-mine/minebars/build.log.",
                "nao carregou": "o Hyprland recusou o plugin. Veja o log em ~/.local/share/quickshell-mine/minebars/build.log."
            })
            text: HyprSync.barsBusy ? "Preparando os botões das janelas (na primeira vez o plugin é compilado, uns 30 s)…"
                : HyprSync.barsLoaded ? "A versão anterior dos botões está em uso. " + (why[HyprSync.barsMsg] ?? HyprSync.barsMsg)
                : "Os botões de minimizar, maximizar e fechar não carregaram: " + (why[HyprSync.barsMsg] ?? HyprSync.barsMsg)
        }
    }
    SetSection {
        visible: !!HyprConf.value("mine:float_all")
        title: "Barra de botões"; icon: "tune"
        subtitle: "Cada janela maximizada ocupa a área útil. Restaurar devolve seu tamanho e posição."
        SetHypr { keys: ["mine:bars_style"] }
        SetHypr { visible: HyprConf.value("mine:bars_style") === "mac"; keys: ["mine:bars_mac_colors"] }
        SetHypr { keys: ["mine:bars_side", "mine:bars_hover", "mine:bars_height", "mine:bars_detect", "mine:bars_app_headers"] }
    }
    SetSection {
        title: "Gelatina"; icon: "animation"
        subtitle: "A janela balança ao ser arrastada ou redimensionada"
        SetHypr { keys: ["decoration:wobble:enabled"] }
        SetExpander {
            visible: !!HyprConf.value("decoration:wobble:enabled")
            icon: "tune"; label: "Ajustes da gelatina"; description: "Intensidade, firmeza e amortecimento do balanço"
            SetHypr { sub: true; keys: ["decoration:wobble:intensity", "decoration:wobble:stiffness", "decoration:wobble:damping"] }
        }
    }
    SetSection {
        title: "Lâmpada mágica"; icon: "minimize"
        subtitle: "Minimizar escorre a janela até o ícone dela na dock; restaurar faz o caminho de volta"
        SetHypr { keys: ["mine:genie"] }
    }
}
