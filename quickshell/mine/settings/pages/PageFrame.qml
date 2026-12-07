// Pagina "Moldura" (kit Set*): composicao (integrado ou independente), parte a parte, contorno, cor, espessura, curvas e o que
// as barras fazem quando um painel abre. Veio de Barras e moldura.
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Moldura"
    subtitle: "A faixa em volta da tela, de onde saem as barras e os painéis"

    SetSection {
        title: "Moldura"; icon: "frame"
        SetChoice {
            icon: "layers"; label: "Composição"
            description: Settings.composition === "mixed"
                ? "Composição mista. Edite cada elemento em Parte a parte."
                : "Escolha como as barras e os painéis se ligam à moldura."
            style: "tiles"; columns: 2; thumbHeight: 96
            options: [["integrated", "Integrado", "frame"], ["independent", "Independente", "cards"]]
            value: Settings.composition
            onPicked: v => Settings.applyComposition(v)
            thumb: Item {
                id: ct
                property var opt
                property bool on
                property bool hovered
                CompPreview {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 8, (parent.height - 4) * 1.6)
                    readonly property bool joined: ct.opt?.[0] === "integrated"
                    dock: ({ bars: joined, launcher: joined, notifications: joined, osd: joined })
                }
            }
        }
        SetExpander {
            icon: "tune"; label: "Parte a parte"; description: "O que sai da moldura e o que flutua"
            lazy: Component {
                Column {
                    width: parent.width
                    Repeater {
                        model: Settings.compParts
                        delegate: SetRow {
                            id: pr
                            required property var modelData
                            sub: true
                            label: modelData.label
                            description: modelData.hint ?? ""
                            readonly property bool docked: Settings.partDocked(modelData.id)
                            UiSeg {
                                options: [[true, "Na moldura", "frame"], [false, "Solto", "cards"]]
                                value: pr.docked
                                onPicked: v => Settings.setPartDocked(pr.modelData.id, v)
                            }
                            UiButton { visible: !!pr.modelData.page; icon: "chevRight"; kind: "ghost"; onClicked: Settings.settingsPage = pr.modelData.page; SetTip { text: "Abrir a página dele" } }
                        }
                    }
                }
            }
        }
        SetRow { icon: "frame"; label: "Contorno na tela"; description: "A faixa fina em volta da tela inteira"; checked: Settings.outline; onToggled: on => Settings.outline = on }
        SetColor {
            visible: Settings.themeOn
            icon: "swatch"; label: "Cor da moldura e das barras"; allowNone: true
            roles: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "surfaceHigh", "primary", "secondary", "tertiary"]
            value: Settings.frameRole; onPicked: v => Settings.frameRole = v
        }
        SetExpander {
            icon: "tune"; label: "Avançado"; description: "Espessura, cantos, curvas e comportamento com painéis"
            SetSlider { sub: true; label: "Espessura do contorno"; description: "A faixa da moldura em volta da tela"; from: 4; to: 14; unit: " px"; def: 6; value: Settings.edge; onMoved: v => Settings.edge = Math.round(v) }
            SetSlider { visible: Settings.roundCustom; sub: true; label: "Arredondamento dos cantos da tela"; description: "O quanto a moldura arredonda os cantos da tela"; from: 8; to: 32; unit: " px"; def: 16; value: Settings.cornerRadius; onMoved: v => Settings.cornerRadiusRaw = Math.round(v) }
            SetSlider { visible: Settings.roundCustom; sub: true; label: "Curva da subida"; description: "Como a faixa sobe até cada barra acoplada"; from: 6; to: 24; unit: " px"; def: 10; value: Settings.fillet; onMoved: v => Settings.filletRaw = Math.round(v) }
            SetSlider { sub: true; label: "Elástico da moldura"; description: "Quanto a moldura (e o conteúdo dos painéis) estica e volta quando algo se move (0 = rígida)"; from: 0; to: 200; step: 5; unit: " %"; def: 60; value: Settings.frameElastic; onMoved: v => Settings.frameElastic = Math.round(v) }
            SetSlider { visible: Settings.roundCustom; sub: true; label: "Cantos do topo das barras"; description: "Arredondamento da ponta das barras que saem da moldura"; from: 6; to: 20; unit: " px"; def: 12; value: Settings.topRadius; onMoved: v => Settings.topRadiusRaw = Math.round(v) }
            SetChoice {
                icon: "dock"; label: "Quando um painel abre"; description: "O que as barras do mesmo lado fazem: abrir espaço, sair ou recolher"
                options: [["push", "Abrir espaço", "swap_horizontal"], ["out", "Sair", "arrow_right"], ["sink", "Recolher", "arrowDown"]]
                value: Settings.barsPanelMode; onPicked: v => Settings.barsPanelMode = v
            }
        }
    }
}
