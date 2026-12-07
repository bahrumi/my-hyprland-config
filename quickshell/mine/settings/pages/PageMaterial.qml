// Pagina "Material" (kit Set*): a escolha Solido / Glassmorphism / Liquid Glass (com os ajustes do Liquid Glass), a transparencia
// e o desfoque (das janelas, via Hyprland, e da moldura). Veio de Tema e cores (Transparencia) e de Janelas (Desfoque).
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Material"
    subtitle: "Sólido, vidro fosco ou Liquid Glass, transparência e desfoque"

    // ---- transparencia ----
    SetSection {
        title: "Transparência"
        icon: "opacity"
        SetChoice {
            icon: "glass"; label: "Material"
            description: Settings.materialEff === "liquid" ? "Vidro do compositor atrás das janelas e lentes nos controles"
                : Settings.materialEff === "glass" ? "Moldura e painéis foscos e translúcidos, sobre o desfoque do Hyprland" : "Moldura e painéis opacos, sem transparência"
            style: "tiles"; tileDesc: true; minTile: 150; thumbHeight: 40; columns: 3
            options: [["solid", "Sólido", "layers", "Painéis opacos"], ["glass", "Glassmorphism", "blur", "Foscos e translúcidos"], ["liquid", "Liquid Glass", "glass", "Vidro e lentes"]]
            value: Settings.materialEff; onPicked: v => Settings.setMaterial(v)
        }
        // Liquid Glass: o vidro do compositor (minebars), ao vivo
        SetSlider {
            visible: Settings.materialEff === "liquid"
            icon: "blur"; label: "Desfoque"; description: "Quanto o vidro embaça o que está atrás"
            from: 0; to: 200; step: 10; unit: " %"; zeroLabel: "Sem desfoque"; def: 100   // acima de 200 o desfoque mostra linhas
            value: Settings.liquidBlur; onMoved: v => Settings.liquidBlur = Math.round(v)
        }
        SetSlider {
            visible: Settings.materialEff === "liquid"
            icon: "wave"; label: "Distorção"; description: "Quanto as bordas do vidro dobram o fundo (barras, moldura e janelas)"
            from: 0; to: 200; step: 10; unit: " %"; zeroLabel: "Sem distorção"; def: 100
            value: Settings.liquidDistort; onMoved: v => Settings.liquidDistort = Math.round(v)
        }
        SetSlider {
            visible: Settings.materialEff === "liquid"
            icon: "window"; label: "Distorção atrás das janelas"; description: "Quanto o corpo das janelas distorce a mais que as barras (100 % = igual)"
            from: 100; to: 300; step: 10; unit: " %"; def: 160
            value: Settings.liquidWindowDistort; onMoved: v => Settings.liquidWindowDistort = Math.round(v)
        }
        SetSlider {
            visible: Settings.materialEff === "liquid"
            icon: "sparkle"; label: "Reflexo na borda"; description: "A linha clara em volta do vidro das janelas, barras e moldura"
            from: 0; to: 60; step: 2; unit: " %"; zeroLabel: "Sem reflexo"; def: 18
            value: Settings.liquidRim; onMoved: v => Settings.liquidRim = Math.round(v)
        }
        SetSlider {
            visible: Settings.glass && !Settings.glassAuto
            icon: "opacity"; label: Settings.glassSplit ? "Opacidade do fundo" : "Opacidade do vidro"; description: "Quanto menor, mais se vê o que está atrás"
            from: 50; to: 100; step: 5; unit: " %"; def: 60   // abaixo de 50 o texto dos paineis perde contraste e o desfoque some
            value: Settings.glassOpacity; onMoved: v => Settings.glassOpacity = Math.round(v)
        }
        SetSlider {
            enabled: Settings.materialEff !== "solid"
            icon: "sparkle"; label: "Brilho do vidro"; description: Settings.materialEff === "solid" ? "Só vale com Glassmorphism ou Liquid Glass" : "Um fio de luz no topo das barras, painéis e janelas flutuantes (0 = sem)"
            from: 0; to: 100; step: 5; unit: " %"; def: 55
            value: Settings.glassRim; onMoved: v => Settings.glassRim = Math.round(v)
        }
    }


    // ---- blur global do Hyprland e da moldura ----
    SetSection {
        title: "Desfoque das janelas"; icon: "blur"
        subtitle: "Vale para todas as janelas, inclusive a moldura (o Hyprland só aceita um valor global)"
        SetRow { icon: "cog"; label: "Controlar o desfoque por aqui"; description: "Desligado, vale o que estiver nos seus arquivos do Hyprland"; checked: Settings.blurManaged; onToggled: on => Settings.blurManaged = on }
        SetRow { enabled: Settings.blurManaged; icon: "blur"; label: "Desfoque ligado"; description: "Desfoca o que fica atrás de janelas e painéis translúcidos"; checked: Settings.blurEnabled; onToggled: on => Settings.blurEnabled = on }
        SetSlider { enabled: Settings.blurManaged; icon: "resize"; label: "Tamanho"; from: 1; to: 20; def: 3; value: Settings.blurSize; onMoved: v => Settings.blurSize = Math.round(v) }
        SetSlider { enabled: Settings.blurManaged; icon: "layers"; label: "Passes"; description: "Mais passes dão um desfoque mais suave, mas gastam mais da placa de vídeo"; from: 1; to: 8; def: 4; value: Settings.blurPasses; onMoved: v => Settings.blurPasses = Math.round(v) }
        SetRow { icon: "wallpaper"; label: "Vidro leve na moldura"; description: "A moldura e os painéis desfocam só o wallpaper, já pronto, em vez de tudo o que está atrás: gasta bem menos da placa de vídeo. Sobre janelas, o vidro mostra o wallpaper"; checked: Settings.frameXray; onToggled: on => Settings.frameXray = on }
    }
    SetSection {
        title: "Desfoque da moldura"; icon: "grain"
        subtitle: "Só da moldura e das barras; a força segue o desfoque das janelas"
        SetRow { icon: "blur"; label: "Desfocar o fundo da moldura"; description: "Borra o que fica atrás da moldura e das barras"; checked: Settings.shellBlur; onToggled: on => Settings.shellBlur = on }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Opacidade automática e ajustes finos do desfoque"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Opacidade automática e camadas separadas, ruído, contraste, brilho e vibração do desfoque"
            SetGroup { label: "Transparência"
                visible: Settings.glass
                SetRow {
                    sub: true; label: "Opacidade automática"; description: "Ajusta sozinha pelo wallpaper (agora " + Settings.glassOpacityAuto + " %)"
                    checked: Settings.glassAuto; onToggled: on => Settings.glassAuto = on
                }
                SetRow {
                    sub: true; label: "Separar fundo e cartões"; description: "Fundo e cartões com opacidades diferentes"
                    checked: Settings.glassSplit; onToggled: on => Settings.glassSplit = on
                }
                SetSlider {
                    visible: Settings.glassSplit
                    sub: true; label: "Opacidade dos cartões"
                    from: 10; to: 100; step: 5; unit: " %"; def: 60
                    value: Settings.glassContent; onMoved: v => Settings.glassContent = Math.round(v)
                }
            }
            SetGroup { label: "Desfoque das janelas"
                enabled: Settings.blurManaged
                SetSlider { sub: true; label: "Ruído"; from: 0; to: 100; unit: " ‰"; value: Settings.blurNoise; onMoved: v => Settings.blurNoise = Math.round(v) }
                SetSlider { sub: true; label: "Contraste"; from: 0; to: 200; unit: " %"; value: Settings.blurContrast; onMoved: v => Settings.blurContrast = Math.round(v) }
                SetSlider { sub: true; label: "Brilho"; from: 0; to: 200; unit: " %"; value: Settings.blurBrightness; onMoved: v => Settings.blurBrightness = Math.round(v) }
                SetSlider { sub: true; label: "Vibração de cor"; from: 0; to: 100; unit: " %"; value: Settings.blurVibrancy; onMoved: v => Settings.blurVibrancy = Math.round(v) }
            }
        }
    }
}
