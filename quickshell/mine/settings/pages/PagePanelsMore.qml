// Painel "Tela e cantos" (secoes do kit dentro da pagina Paineis): visao geral (grade de workspaces), barra lateral esquerda,
// luz noturna, protecao contra clarao e cantos ativos (o equalizador mora na pagina Som).
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

Column {
    spacing: SetK.xl

    // horario da luz noturna: 0-23 h e 0-59 min; "7:05" vira "07:05"
    function timeOk(t) { const m = /^(\d{1,2}):(\d{2})$/.exec(t.trim()); return !!m && +m[1] < 24 && +m[2] < 60 }
    function padTime(t) { return t.trim().replace(/^(\d):/, "0$1:") }
    // maior "Tamanho de cada workspace" que ainda muda algo: acima disso a grade ja ocupa a tela (0,9 da largura, 0,82 da altura)
    readonly property int overviewMaxScale: Math.max(5, Math.floor(Math.min(90 / Settings.overviewCols, 82 / Settings.overviewRows)))

    SetSection {
        title: "Visão geral"; icon: "layers"; subtitle: "A grade com todos os workspaces; abre pela ação Visão geral"
        SetRow { icon: "layers"; label: "Usar a visão geral"; description: "Mostra todos os workspaces numa grade para escolher um"; checked: Settings.overviewOn; onToggled: on => Settings.overviewOn = on }
        SetSlider { icon: "view_grid"; label: "Linhas"; from: 1; to: 4; def: 2; ticks: true; value: Settings.overviewRows; onMoved: v => Settings.overviewRows = Math.round(v) }
        SetSlider { icon: "view_column"; label: "Colunas"; from: 1; to: 8; def: 5; ticks: true; value: Settings.overviewCols; onMoved: v => Settings.overviewCols = Math.round(v) }
        SetExpander {
            icon: "tune"; label: "Avançado"; description: "Tamanho de cada workspace e ordem da grade"
            SetSlider { sub: true; label: "Tamanho de cada workspace"; description: "Automático: o shell escolhe o tamanho"; from: 0; to: overviewMaxScale; unit: " %"; zeroLabel: "Automático"; def: 0; value: Settings.overviewScale; onMoved: v => Settings.overviewScale = Math.round(v) }
            SetRow { sub: true; label: "Da direita para a esquerda"; description: "Inverte a ordem dos workspaces na grade"; checked: Settings.overviewRtl; onToggled: v => Settings.overviewRtl = v }
            SetRow { sub: true; label: "De baixo para cima"; description: "Começa a contar pela linha de baixo"; checked: Settings.overviewBtt; onToggled: v => Settings.overviewBtt = v }
        }
    }

    SetSection {
        title: "Barra lateral esquerda"; icon: "dock"
        SetRow { icon: "frame"; label: "Acoplada à moldura"; description: "Sai da borda como uma barra; desligado, flutua. Abre por um canto ativo ou pela ação Barra lateral esquerda"; checked: Settings.leftDocked; onToggled: on => Settings.leftDocked = on }
    }

    SetSection {
        title: "Luz noturna"; icon: "night"
        subtitle: !NightLight.available ? "Indisponível" : (NightLight.active ? "Ligada agora (" + Settings.nightTemp + " K)" : "Desligada agora")
        SetRow { visible: !NightLight.available; icon: "info"; label: "Falta o programa da luz noturna"; description: "O hyprsunset não está instalado."
            below: DetailsLine { cmd: "sudo pacman -S hyprsunset" } }
        SetRow {
            enabled: NightLight.available
            icon: NightLight.active ? "sun" : "night"; label: NightLight.active ? "Desligar agora" : "Ligar agora"; description: "Também pelo clique direito no botão Luz noturna do painel"
            UiButton { text: NightLight.active ? "Desligar" : "Ligar"; kind: NightLight.active ? "ghost" : "accent"; onClicked: NightLight.toggle() }
        }
        SetSlider { enabled: NightLight.available; icon: "thermo"; label: "Temperatura"; description: "Menor = mais quente"; from: 1200; to: 6500; step: 100; unit: " K"; def: 4500; value: Settings.nightTemp; onMoved: v => Settings.nightTemp = Math.round(v / 100) * 100 }
        SetSlider { enabled: NightLight.available; icon: "sun"; label: "Brilho"; description: "Reduz o brilho da imagem junto com a cor"; from: 25; to: 100; unit: " %"; def: 100; value: Settings.nightGamma; onMoved: v => NightLight.setGamma(Math.round(v)) }
        SetRow { enabled: NightLight.available; icon: "timer"; label: "Ligar sozinha no horário"; checked: Settings.nightAuto; onToggled: on => Settings.nightAuto = on }
        SetRow {
            visible: Settings.nightAuto; enabled: NightLight.available
            sub: true; label: "Horário"; description: "De uma hora a outra, no formato 19:00"
            UiField { width: 70; text: Settings.nightFrom; horizontalAlignment: Text.AlignHCenter; onEditingFinished: { if (timeOk(text)) Settings.nightFrom = padTime(text); text = Qt.binding(() => Settings.nightFrom) } }
            UiText { text: "às"; color: Theme.muted; font.pixelSize: 13 }
            UiField { width: 70; text: Settings.nightTo; horizontalAlignment: Text.AlignHCenter; onEditingFinished: { if (timeOk(text)) Settings.nightTo = padTime(text); text = Qt.binding(() => Settings.nightTo) } }
        }
    }

    SetSection {
        title: "Proteção contra clarão"; icon: "sun"
        SetRow { icon: "sun"; label: "Escurecer clarões"; description: "Escurece a tela quando um site branco aparece de repente; usa mais a placa de vídeo"; checked: Settings.antiFlash; onToggled: on => Settings.antiFlash = on }
        SetSlider { visible: Settings.antiFlash; icon: "gauge"; label: "Intensidade"; description: "Quanto a tela escurece"; from: 0; to: 100; unit: " %"; def: 50; value: Settings.antiFlashStrength; onMoved: v => Settings.antiFlashStrength = Math.round(v) }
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
        SetExpander {
            icon: "tune"; label: "Avançado"; description: "Espera, tela cheia e tamanho das zonas"
            summary: Settings.hotCornerW + " × " + Settings.hotCornerH + " px" + (Settings.hotCornerVisualize ? " · visíveis" : "")
            SetSlider { visible: !Settings.hotCornerClick; sub: true; label: "Esperar antes de agir"; description: "Tempo com o mouse parado no canto até a ação disparar"; from: 0; to: 1000; step: 50; unit: " ms"; def: 250; value: Settings.hotCornerDelay; onMoved: v => Settings.hotCornerDelay = Math.round(v / 50) * 50 }
            SetRow { sub: true; label: "Desativar em tela cheia"; description: "Sem cantos ativos em jogos e vídeos"; checked: Settings.hotCornerHideFs; onToggled: on => Settings.hotCornerHideFs = on }
            SetSlider { sub: true; label: "Largura da zona"; from: 1; to: 250; unit: " px"; def: 4; value: Settings.hotCornerW; onMoved: v => Settings.hotCornerW = Math.round(v) }
            SetSlider { sub: true; label: "Altura da zona"; from: 1; to: 60; unit: " px"; def: 4; value: Settings.hotCornerH; onMoved: v => Settings.hotCornerH = Math.round(v) }
            SetRow { sub: true; label: "Mostrar as zonas"; description: "Pinta a área de cada canto"; checked: Settings.hotCornerVisualize; onToggled: on => Settings.hotCornerVisualize = on }
        }
    }
}
