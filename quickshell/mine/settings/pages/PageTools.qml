// Pagina "Ferramentas" (kit Set*): captura (acoes e seletor de area), gravacao de tela, prateleira de arquivos e painel de jogo.
import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Ferramentas"
    subtitle: "Captura, gravação de tela, prateleira de arquivos e painel de jogo"

    // idiomas da traducao da tela (a mesma lista do tradutor da barra lateral, left/LeftTranslator.qml, sem "Detectar")
    readonly property var langs: [["pt", "Português"], ["en", "Inglês"], ["es", "Espanhol"], ["fr", "Francês"], ["de", "Alemão"],
        ["it", "Italiano"], ["ja", "Japonês"], ["ko", "Coreano"], ["zh", "Chinês"], ["ru", "Russo"], ["ar", "Árabe"], ["hi", "Hindi"], ["tr", "Turco"],
        ["nl", "Holandês"], ["pl", "Polonês"], ["uk", "Ucraniano"], ["sv", "Sueco"], ["el", "Grego"], ["he", "Hebraico"], ["id", "Indonésio"],
        ["vi", "Vietnamita"], ["th", "Tailandês"], ["fa", "Persa"], ["la", "Latim"]]
    function langName(c) { return (langs.find(l => l[0] === c) ?? [c, c])[1] }

    // ---- captura ----
    SetSection {
        title: "Captura"; icon: "camera"
        subtitle: "Arraste uma área ou clique numa janela; teclas 1-6 trocam a ação, C a forma, Enter pega a tela toda"
        SetBlock {
            Flow {
                width: parent.width
                spacing: SetK.sm
                Repeater {
                    model: Capture.actions
                    delegate: UiButton { required property var modelData; icon: modelData.icon; text: modelData.label; onClicked: { Settings.settingsOpen = false; Qt.callLater(() => Capture.start(modelData.id)) } }
                }
            }
        }
        SetRow {
            icon: "folder"; label: "Pasta das capturas"; description: "Vazio: a área só é copiada e a tela inteira vai para " + Xdg.pictures.replace(Quickshell.env("HOME"), "~") + "/Screenshots"
            UiField { width: 240; text: Settings.shotDir; placeholderText: "Vazio: só copiar"; onEditingFinished: Settings.shotDir = text.trim() }
        }
        SetRow { visible: Capture.lastMsg !== ""; icon: "info"; label: "Última"; description: Capture.lastMsg }
    }

    // ---- gravacao ----
    SetSection {
        title: "Gravação de tela"; icon: "record"
        subtitle: Recorder.active ? "Gravando " + Recorder.elapsed : "A tela inteira ou uma área (ação Gravar do seletor, botão do Início ou módulo da barra)"
        SetRow {
            icon: Recorder.active ? "stopCircle" : "recordRec"; label: Recorder.active ? "Gravando " + Recorder.elapsed : "Gravar a tela inteira"
            UiButton { icon: Recorder.active ? "stopCircle" : "monitor"; text: Recorder.active ? "Parar" : "Gravar"; kind: Recorder.active ? "danger" : "accent"; onClicked: { if (Recorder.active) Recorder.stop(); else { Settings.settingsOpen = false; Qt.callLater(() => Recorder.start(false)) } } }
            UiButton { icon: "folderOpen"; text: "Abrir a pasta"; kind: "ghost"; onClicked: Qt.openUrlExternally("file://" + Recorder.dir) }
        }
        SetChoice {
            icon: "speaker"; label: "Áudio"
            options: [["none", "Sem som", "volumeOff"], ["system", "Som do PC", "speaker"], ["mic", "Microfone", "mic"], ["both", "Os dois", "headphones"]]
            value: Settings.recAudio; onPicked: v => Settings.recAudio = v
        }
        SetSlider { icon: "speed"; label: "Quadros por segundo"; from: 0; to: 144; unit: " fps"; zeroLabel: "Do monitor"; def: 0; value: Settings.recFps; onMoved: v => Settings.recFps = Math.round(v) }
        SetRow { icon: "folder"; label: "Pasta das gravações"; UiField { width: 240; text: Settings.recDir; placeholderText: "$VIDEOS/Recordings"; onEditingFinished: Settings.recDir = text.trim() || "$VIDEOS/Recordings" } }
    }

    // ---- prateleira ----
    SetSection {
        title: "Prateleira de arquivos"; icon: "layers"
        subtitle: "Solte arquivos num cartão na lateral e arraste depois para outro lugar; também pelo launcher: /prateleira"
        SetRow {
            icon: "layers"; label: "Abrir ou fechar a prateleira"; description: { const n = Settings.list(Settings.shelfFiles).length; return n === 0 ? "Vazia: solte arquivos nela para guardar" : n === 1 ? "1 arquivo guardado" : n.toLocaleString(Qt.locale("pt_BR"), "f", 0) + " arquivos guardados" }
            UiButton { text: "Abrir"; kind: "accent"; onClicked: Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "shelf", "toggle"]) }
        }
    }

    // ---- painel de jogo ----
    SetSection {
        title: "Painel de jogo"; icon: "gamepad"
        subtitle: "Mini-janelas por cima de tudo: mira, notas, imagem, gravação, volume e sistema"
        SetRow {
            icon: "gamepad"; label: "Abrir o painel"; description: "Aberto você move e fixa; as fixadas não pegam o mouse."
            UiButton { text: "Abrir"; kind: "accent"; onClicked: { Settings.settingsOpen = false; Quickshell.execDetached(["qs", "-c", "mine", "ipc", "call", "overlay", "open"]) } }
        }
        SetSlider { icon: "opacity"; label: "Opacidade das janelas fixadas"; from: 20; to: 100; unit: " %"; value: Settings.overlayPinnedOpacity; onMoved: v => Settings.overlayPinnedOpacity = Math.round(v) }
        SetSlider { icon: "image"; label: "Tamanho da imagem flutuante"; from: 10; to: 150; unit: " %"; value: Settings.overlayImageScale; onMoved: v => Settings.overlayImageScale = Math.round(v) }
        SetExpander {
            icon: "target"; label: "Mira"; description: "Formato, tamanho e cor"
            SetChoice {
                sub: true; label: ""
                style: "tiles"; columns: 4; thumbHeight: 48
                options: [["cross", "Cruz"], ["dot", "Ponto"], ["both", "Cruz e ponto"], ["circle", "Círculo"]]
                value: Settings.overlayCrossStyle; onPicked: v => Settings.overlayCrossStyle = v
                thumb: Item {
                    id: ct
                    property var opt
                    property bool on
                    property bool hovered
                    readonly property string m: opt ? opt[0] : "cross"
                    readonly property color c: Settings.overlayCrossColor
                    Rectangle { visible: ct.m === "cross" || ct.m === "both"; anchors.centerIn: parent; width: 22; height: 2; color: ct.c }
                    Rectangle { visible: ct.m === "cross" || ct.m === "both"; anchors.centerIn: parent; width: 2; height: 22; color: ct.c }
                    Rectangle { visible: ct.m === "dot" || ct.m === "both"; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: ct.c }
                    Rectangle { visible: ct.m === "circle"; anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: "transparent"; border.width: 2; border.color: ct.c }
                }
            }
            SetSlider { sub: true; label: "Tamanho da mira"; from: 8; to: 60; unit: " px"; value: Settings.overlayCrossSize; onMoved: v => Settings.overlayCrossSize = Math.round(v) }
            SetColor { sub: true; label: "Cor da mira"; mode: "hex"; value: Settings.overlayCrossColor; onPicked: v => Settings.overlayCrossColor = v.toString() }
        }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Seletor de área, busca por imagem e tradução"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Contornos e linhas-guia do seletor, busca por imagem e idioma da tradução"
            SetGroup { label: "Captura"
                SetRow { sub: true; label: "Contornar todas as janelas"; description: "No seletor de área, desenha o contorno de cada janela"; checked: Settings.regionOutlines; onToggled: on => Settings.regionOutlines = on }
                SetRow { sub: true; label: "Linhas-guia seguindo o cursor"; description: "No seletor de área, duas linhas que cruzam no cursor"; checked: Settings.regionAimLines; onToggled: on => Settings.regionAimLines = on }
                SetRow { sub: true; label: "Endereço da busca por imagem"; description: "A imagem enviada vai no fim do endereço"; UiField { width: 260; text: Settings.imageSearchUrl; placeholderText: "https://lens.google.com/uploadbyurl?url="; onEditingFinished: Settings.imageSearchUrl = text.trim() } }
                SetRow {
                    sub: true; label: "Traduzir para"; description: "O mesmo idioma do tradutor do painel: " + page.langName(Settings.screenTranslationTarget)
                    below: Flow {
                        width: parent ? parent.width : 300; spacing: 6; bottomPadding: SetK.sm
                        Repeater {
                            model: page.langs
                            delegate: UiButton {
                                required property var modelData
                                text: modelData[1]
                                checked: Settings.screenTranslationTarget === modelData[0]
                                onClicked: { Settings.trTarget = modelData[0]; Settings.translateTarget = "" }
                            }
                        }
                    }
                }
                SetRow { sub: true; label: "Atalhos de captura"; description: "Print Screen e os outros ficam em Atalhos de teclado"; link: true; onClicked: Settings.settingsPage = "keys" }
            }
        }
    }
}
