// Pagina "Janelas" (kit Set*): previa de duas janelas com espacos, borda e cantos, sombras, foco, layout e ajustes do Hyprland.
// Desfoque fica em Material; janelas tradicionais, gelatina e lampada em Janelas tradicionais. So o que voce muda vira override (HyprConf.qml).
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import qs.config
import qs.settings
import qs.ui
import qs.wallpaper

SetPage {
    id: page
    title: "Janelas"
    subtitle: "Espaços, bordas, sombras, foco e layout (Hyprland)"
    Component.onCompleted: if (!page.indexOnly) HyprConf.refresh()

    readonly property int gIn: HyprConf.value("general:gaps_in") ?? 5
    readonly property int gOut: HyprConf.value("general:gaps_out") ?? 10
    readonly property int bSize: HyprConf.value("general:border_size") ?? 2
    readonly property int rnd: HyprConf.value("decoration:rounding") ?? 10
    readonly property bool shOn: !!HyprConf.value("decoration:shadow:enabled")
    readonly property real shRange: HyprConf.value("decoration:shadow:range") ?? 15
    readonly property color shCol: {
        const m = Settings.winShadowMode, a = Settings.winShadowAlpha / 100
        const c = m === "theme" ? Theme.role(Settings.winShadowRole) : m === "custom" ? Settings.winShadowColor : "black"
        return m === "" ? Qt.rgba(0, 0, 0, 0.35) : Qt.rgba(c.r, c.g, c.b, a)
    }
    readonly property int nChanged: Object.keys(HyprConf.cfg).length
    Timer { id: refreshT; interval: 900; onTriggered: HyprConf.refresh() }

    // ---- previa: duas janelas sobre o wallpaper (parada; muda junto com as opcoes) ----
    preview: SetPreview {
        height: 200
        RoundImage {
            anchors.fill: parent
            radius: SetK.boxRadius + 3
            source: Wallpaper.current !== "" ? Wallpaper.stillUrl(Wallpaper.current) : ""
            sourceSize: Qt.size(640, 360)
        }
        Item {
            id: stage
            anchors.fill: parent
            readonly property real k: 0.7   // px reais -> px da previa
            readonly property real o: Math.max(6, page.gOut * k + 6)
            readonly property real g: page.gIn * k * 2
            readonly property real bw: Math.max(0, page.bSize * k * 1.5)
            Repeater {
                model: 3
                delegate: Item {
                    id: w
                    required property int index
                    // esquerda inteira; direita dividida em duas
                    readonly property real colW: (stage.width - stage.o * 2 - stage.g) * (index === 0 ? 0.58 : 0.42)
                    readonly property real rowH: (stage.height - stage.o * 2 - stage.g)
                    x: stage.o + (index === 0 ? 0 : (stage.width - stage.o * 2 - stage.g) * 0.58 + stage.g)
                    y: stage.o + (index === 2 ? rowH / 2 + stage.g / 2 : 0)
                    width: colW
                    height: index === 0 ? stage.height - stage.o * 2 : (stage.height - stage.o * 2 - stage.g) / 2
                    RectangularShadow {
                        anchors.fill: win
                        visible: page.shOn
                        radius: win.radius
                        blur: page.shRange * 0.6
                        offset.y: Settings.winShadowMode === "" ? 0 : Settings.winShadowOffset * 0.5
                        color: page.shCol
                    }
                    Rectangle {
                        id: win
                        anchors.fill: parent
                        radius: Math.min(page.rnd * stage.k * 1.4, Math.min(width, height) / 2)
                        color: Theme.bg
                        border.width: stage.bw; border.color: w.index === 0 ? Theme.accent : Theme.cardHi
                        Row { x: 10; y: 8; spacing: 4; Repeater { model: 3; Rectangle { width: 6; height: 6; radius: 3; color: Theme.muted; opacity: 0.7 } } }
                        Column {
                            x: 10; y: 24; spacing: 6
                            Repeater { model: [0.7, 0.5, 0.6]; Rectangle { required property real modelData; width: Math.max(0, win.width * modelData - 20); height: 5; radius: 3; color: Theme.text; opacity: 0.18 } }
                        }
                    }
                }
            }
        }
    }

    // ---- espacos, bordas, cantos ----
    SetSection {
        title: "Espaços e bordas"; icon: "window"
        subtitle: page.nChanged > 0 ? (page.nChanged === 1 ? "1 ajuste seu por cima" : page.nChanged + " ajustes seus por cima") + " dos arquivos do Hyprland" : "Valem na hora; \"Restaurar\" volta ao que está nos arquivos do Hyprland"
        SetHypr { keys: ["general:gaps_in", "general:gaps_out", "mine:single_gaps_out", "general:border_size"].concat(Settings.roundCustom ? ["decoration:rounding"] : []).concat(["decoration:active_opacity"]) }
        SetRow {
            visible: page.nChanged > 0
            icon: "restore"; label: "Restaurar tudo"; description: "Desfaz o que você mudou aqui e no monitor; volta ao que está nos seus arquivos do Hyprland"
            UiButton { text: "Restaurar"; kind: "ghost"; onClicked: { HyprConf.resetAll(); refreshT.restart() } }
        }
    }

    // ---- sombras das janelas ----
    SetSection {
        title: "Sombras"; icon: "layers"
        subtitle: "A sombra (ou o brilho colorido) em volta das janelas"
        SetHypr { keys: ["decoration:shadow:enabled", "decoration:shadow:range", "decoration:shadow:render_power"] }
        SetChoice {
            visible: page.shOn
            icon: "palette"; label: "Cor da sombra"
            style: "tiles"; columns: 4; thumbHeight: 40
            options: [["", "A do meu Hyprland", "cog"], ["dark", "Sombra preta", "night"], ["theme", "Brilho do tema", "palette"], ["custom", "Outra cor", "eyedropper"]]
            value: Settings.winShadowMode
            onPicked: v => Settings.winShadowMode = v
        }
        SetColor { visible: page.shOn && Settings.winShadowMode === "theme"; sub: true; label: "Cor do tema"; value: Settings.winShadowRole; roles: ["primary", "secondary", "tertiary", "primaryContainer", "secondaryContainer", "tertiaryContainer", "outline", "text"]; onPicked: v => Settings.winShadowRole = v }
        SetColor { visible: page.shOn && Settings.winShadowMode === "custom"; sub: true; label: "Minha cor"; mode: "hex"; value: Settings.winShadowColor; onPicked: v => Settings.winShadowColor = v.toString() }
    }

    // ---- foco e layout ----
    SetSection {
        title: "Foco e arrasto"; icon: "target"
        SetHypr { keys: ["decoration:dim_inactive", "decoration:dim_strength", "general:resize_on_border", "general:extend_border_grab_area"] }
    }
    SetSection {
        title: "Layout"; icon: "view_column"
        subtitle: "Como as janelas se organizam sozinhas"
        SetHypr { keys: ["general:layout"] }
    }

    // ---- ajustes do Hyprland (o que sobra) ----
    SetSection {
        title: "Sistema"; icon: "cog"
        subtitle: "Cursor, telas, jogos e pequenos comportamentos do Hyprland"
        SetRow {
            visible: sysH.changed > 0
            icon: "restore"; label: "Restaurar esta seção"; description: sysH.changed === 0 ? "Nada mudado aqui" : sysH.changed === 1 ? "1 opção trocada aqui" : sysH.changed + " opções trocadas aqui"
            UiButton { text: "Restaurar"; kind: "ghost"; onClicked: { sysH.restore(); refreshT.restart() } }
        }
        SetRow {
            icon: "refresh"; label: "Ler os valores de novo"; description: "Pergunta ao Hyprland o que está valendo agora"
            UiButton { text: "Ler"; kind: "ghost"; onClicked: HyprConf.refresh() }
        }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Cantos, sombras, layout e ajustes do Hyprland"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Forma dos cantos, sombra da janela em foco, ajustes do layout e pequenos comportamentos do Hyprland"
            SetGroup { label: "Espaços e bordas"
                SetHypr { sub: true; keys: ["decoration:rounding_power", "decoration:inactive_opacity", "general:gaps_workspaces"] }
            }
            SetGroup { label: "Sombras"
                visible: page.shOn && Settings.winShadowMode !== ""
                SetSlider { sub: true; label: "Intensidade"; from: 0; to: 100; unit: " %"; value: Settings.winShadowAlpha; onMoved: v => Settings.winShadowAlpha = Math.round(v) }
                SetSlider { sub: true; label: "Deslocamento para baixo"; description: "Afasta a sombra da janela, para baixo"; from: 0; to: 20; unit: " px"; value: Settings.winShadowOffset; onMoved: v => Settings.winShadowOffset = Math.round(v) }
                SetRow { sub: true; label: "Só na janela em foco"; description: "As outras ficam sem sombra"; checked: Settings.winShadowFocusOnly; onToggled: on => Settings.winShadowFocusOnly = on }
            }
            SetGroup { label: "Layout"
                SetHypr { sub: true; keys: ["dwindle:preserve_split", "dwindle:smart_split", "dwindle:force_split", "dwindle:default_split_ratio"] }
                SetHypr { sub: true; keys: ["master:orientation", "master:mfact", "master:new_status"] }
                SetHypr { sub: true; keys: ["group:auto_group", "binds:workspace_back_and_forth", "binds:allow_workspace_cycles"] }
            }
            SetGroup { label: "Sistema"
                SetHypr { id: sysH; sub: true; group: "system" }
            }
        }
    }
}
