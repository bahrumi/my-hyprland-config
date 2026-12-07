// Pagina "Formas" (kit Set*): arredondamento, cantos por parte e fundo OLED. Veio de Tema e cores (Formas e superficies).
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Formas"
    subtitle: "Arredondamento dos cantos e superfícies"

    // ---- formas e superficies ----
    SetSection {
        title: "Formas e superfícies"
        icon: "squareRounded"
        SetSlider {
            visible: !Settings.roundCustom
            icon: "squareRounded"; label: "Arredondamento"; description: "Os cantos de tudo de uma vez: moldura, barras, painéis, miniaturas e janelas (que ficam encaixadas na curva da moldura)"
            from: 0; to: 125; step: 5; unit: " %"; def: 100
            value: Settings.roundness; onMoved: v => Settings.roundness = Math.round(v)
        }
        SetRow {
            icon: "tune"; label: "Ajustar cada canto"; description: "Em vez de um controle só, cada parte ganha o próprio arredondamento na página dela (Barras, Início, Avisos, Launcher, Wallpaper)"
            checked: Settings.roundCustom; onToggled: on => Settings.roundCustom = on
        }
        SetRow {
            icon: "night"; label: "Fundo OLED"; description: Settings.themeModeEff === "light" ? "Só no tema escuro" : "Fundos pretos puros; economizam energia em telas OLED"
            enabled: Settings.themeModeEff !== "light"
            checked: Settings.uiOled; onToggled: on => Settings.uiOled = on
        }
    }
}
