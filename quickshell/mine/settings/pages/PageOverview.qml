// Pagina "Visao geral e cantos" (kit Set*): a grade de workspaces (Visao geral) e os cantos ativos. Veio de Paineis > Tela e cantos.
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Visão geral e cantos"
    subtitle: "A grade de workspaces e as ações nos cantos da tela"

    // maior "Tamanho de cada workspace" que ainda muda algo: acima disso a grade ja ocupa a tela (0,9 da largura, 0,82 da altura)
    readonly property int overviewMaxScale: Math.max(5, Math.floor(Math.min(90 / Settings.overviewCols, 82 / Settings.overviewRows)))

    SetSection {
        title: "Visão geral"; icon: "layers"; subtitle: "A grade com todos os workspaces; abre pela ação Visão geral"
        SetRow { icon: "layers"; label: "Usar a visão geral"; description: "Mostra todos os workspaces numa grade para escolher um"; checked: Settings.overviewOn; onToggled: on => Settings.overviewOn = on }
        SetSlider { icon: "view_grid"; label: "Linhas"; from: 1; to: 4; def: 2; ticks: true; value: Settings.overviewRows; onMoved: v => Settings.overviewRows = Math.round(v) }
        SetSlider { icon: "view_column"; label: "Colunas"; from: 1; to: 8; def: 5; ticks: true; value: Settings.overviewCols; onMoved: v => Settings.overviewCols = Math.round(v) }
    }


    SetSection {
        title: "Cantos ativos"; icon: "arrow_top_left"; subtitle: "Encostar o mouse num canto da tela faz uma ação"
        SetExpander {
            icon: "arrow_top_left"; label: "Ação de cada canto"; description: "Escolha o que acontece em cada canto da tela"
            lazy: Component {
                SetBlock {
                    sub: true
                    Repeater {
                        model: [["tl", "Canto de cima, esquerda"], ["tr", "Canto de cima, direita"], ["bl", "Canto de baixo, esquerda"], ["br", "Canto de baixo, direita"]]
                        delegate: Column {
                            required property var modelData
                            width: parent.width; spacing: 6
                            UiText { text: modelData[1]; color: Theme.text; font.pixelSize: 13 }
                            Flow {
                                width: parent.width; spacing: 4
                                Repeater {
                                    model: HotCorners.actions
                                    delegate: UiButton {
                                        required property var modelData
                                        readonly property string corner: parent.parent.modelData[0]
                                        text: modelData[1]
                                        kind: (Settings.hotCorners || {})[corner] === modelData[0] || (!(Settings.hotCorners || {})[corner] && modelData[0] === "") ? "accent" : "ghost"
                                        onClicked: { const c = Object.assign({}, Settings.hotCorners || {}); c[corner] = modelData[0]; Settings.hotCorners = c }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        SetRow { icon: "cursorMove"; label: "Agir só ao clicar"; description: "A ação dispara no clique, não ao encostar o mouse no canto"; checked: Settings.hotCornerClick; onToggled: on => Settings.hotCornerClick = on }
        SetRow { icon: "volume"; label: "Roda do mouse nos cantos de baixo"; description: "Canto esquerdo muda o brilho (só em telas com controle), o direito muda o volume"; checked: Settings.hotCornerWheel; onToggled: on => Settings.hotCornerWheel = on }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Grade da visão geral e zonas dos cantos"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Tamanho e ordem da grade, espera, tela cheia e tamanho das zonas dos cantos"
            SetGroup { label: "Visão geral"
                SetSlider { sub: true; label: "Tamanho de cada workspace"; description: "Automático: o shell escolhe o tamanho"; from: 0; to: page.overviewMaxScale; unit: " %"; zeroLabel: "Automático"; def: 0; value: Settings.overviewScale; onMoved: v => Settings.overviewScale = Math.round(v) }
                SetRow { sub: true; label: "Da direita para a esquerda"; description: "Inverte a ordem dos workspaces na grade"; checked: Settings.overviewRtl; onToggled: v => Settings.overviewRtl = v }
                SetRow { sub: true; label: "De baixo para cima"; description: "Começa a contar pela linha de baixo"; checked: Settings.overviewBtt; onToggled: v => Settings.overviewBtt = v }
            }
            SetGroup { label: "Cantos ativos"
                SetSlider { visible: !Settings.hotCornerClick; sub: true; label: "Esperar antes de agir"; description: "Tempo com o mouse parado no canto até a ação disparar"; from: 0; to: 1000; step: 50; unit: " ms"; def: 250; value: Settings.hotCornerDelay; onMoved: v => Settings.hotCornerDelay = Math.round(v / 50) * 50 }
                SetRow { sub: true; label: "Desativar em tela cheia"; description: "Sem cantos ativos em jogos e vídeos"; checked: Settings.hotCornerHideFs; onToggled: on => Settings.hotCornerHideFs = on }
                SetSlider { sub: true; label: "Largura da zona"; from: 1; to: 250; unit: " px"; def: 4; value: Settings.hotCornerW; onMoved: v => Settings.hotCornerW = Math.round(v) }
                SetSlider { sub: true; label: "Altura da zona"; from: 1; to: 60; unit: " px"; def: 4; value: Settings.hotCornerH; onMoved: v => Settings.hotCornerH = Math.round(v) }
                SetRow { sub: true; label: "Mostrar as zonas"; description: "Pinta a área de cada canto"; checked: Settings.hotCornerVisualize; onToggled: on => Settings.hotCornerVisualize = on }
            }
        }
    }
}
