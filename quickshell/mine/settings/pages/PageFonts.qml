// Pagina "Fontes, icones e cursor" (kit Set*): fontes do shell e do sistema (GTK e Qt), tema e tamanho do cursor e temas de
// icones (apps e Arquivos). Os temas instalados vem de SysTheme.qml. Veio de Tema e cores.
import Quickshell
import QtQuick
import "../../apps/files/shapes.js" as Shapes
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Fontes, ícones e cursor"
    subtitle: "Fontes do shell e do sistema, ponteiro e temas de ícones"
    Component.onCompleted: if (!page.indexOnly) SysTheme.load()   // temas de cursor, icones e fontes instalados


    // lista do que da para instalar (o que ja esta instalado aparece marcado)
    component Downloads: SetBlock {
        id: dl
        property var list: []
        sub: true
        Flow {
            width: parent.width
            spacing: SetK.sm
            Repeater {
                model: dl.list.filter(p => !p.aur || SysTheme.hasYay)
                delegate: Rectangle {
                    id: pr
                    required property var modelData
                    readonly property bool have: SysTheme.installed.indexOf(modelData.pkg) >= 0
                    width: (dl.width - SetK.textX - SetK.pad - SetK.sm) / 2; height: 54; radius: 12
                    color: pm.containsMouse && !have ? Theme.cardHi : "transparent"
                    border.width: 0
                    Column {
                        anchors { left: parent.left; leftMargin: 12; right: pb.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Row {
                            spacing: 6
                            UiText { width: Math.min(implicitWidth, 190); elide: Text.ElideRight; text: pr.modelData.name; color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Rectangle { visible: !!pr.modelData.aur; width: at.implicitWidth + 10; height: 18; radius: 9; color: Theme.tint(0.16); anchors.verticalCenter: parent.verticalCenter
                                UiText { id: at; anchors.centerIn: parent; text: "AUR"; color: Theme.accent; font.pixelSize: 11; font.weight: Font.Bold } }
                        }
                        UiText { width: parent.width; elide: Text.ElideRight; text: pr.modelData.desc; color: Theme.muted; font.pixelSize: 11 }
                    }
                    Rectangle {
                        id: pb
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 30; height: 30; radius: 15
                        color: pr.have ? Theme.tint(0.18) : (pm.containsMouse ? Theme.accent : Theme.cardHi)
                        UiIcon { anchors.centerIn: parent; name: pr.have ? "check" : "download"; size: 15; color: pr.have ? Theme.accent : (pm.containsMouse ? Theme.accentText : Theme.text) }
                    }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; enabled: !pr.have && SysTheme.busy === ""; cursorShape: Qt.PointingHandCursor; onClicked: SysTheme.install(pr.modelData) }
                }
            }
        }
        UiText { width: parent.width; wrapMode: Text.WordWrap; color: Theme.muted; font.pixelSize: 11
            text: "Abre um terminal com o comando (o pacman pede a sua senha lá" + (SysTheme.hasYay ? "; os do AUR usam o yay" : "") + "). Ao fechar, a lista atualiza." }
    }

    // ---- fontes ----
    SetSection {
        title: "Fontes"
        icon: "font"
        SetBlock {
            Rectangle {
                width: parent.width; height: fprev.implicitHeight + 24; radius: 12; color: Theme.track
                Column {
                    id: fprev
                    x: 14; y: 12; width: parent.width - 28; spacing: 4
                    UiText { text: "Bom dia, " + Profile.name + " — 12:34"; color: Theme.text; font.family: Theme.fontTitle; font.pixelSize: 20; font.weight: Font.Bold }
                    UiText { width: parent.width; elide: Text.ElideRight; text: "A rápida raposa marrom pula sobre o cão preguiçoso. 0123456789"; color: Theme.muted; font.pixelSize: 13 }
                    UiText { text: "$ qs -c mine ipc call panels status"; color: Theme.accent; font.pixelSize: 12; font.family: Theme.mono }
                }
            }
        }
        SetExpander {
            icon: "textBox"; label: "Escolher as fontes"; description: "Interface: " + Theme.font
            SetBlock {
                sub: true
                OptionsForm {
                    width: parent.width
                    schema: [{ key: "fontUi", label: "Interface", type: "font" }, { key: "fontTitle", label: "Títulos", type: "font" }, { key: "fontMono", label: "Monoespaçada", type: "font" }]
                    get: k => Settings[k]
                    set: (k, v) => Settings[k] = v
                }
            }
        }
    }

    // aviso do que esta rodando
    SetSection {
        visible: SysTheme.busy !== "" || SysTheme.msg !== ""
        title: ""
        SetRow { icon: SysTheme.busy !== "" ? "refresh" : "info"; label: SysTheme.busy || SysTheme.msg.replace(/^1 arquivo\(s\) de fonte instalado\(s\)/, "1 arquivo de fonte instalado").replace("arquivo(s) de fonte instalado(s)", "arquivos de fonte instalados") }
    }

    // ---- fontes do sistema (GTK e Qt) ----
    SetSection {
        title: "Fontes do sistema"; icon: "font"
        subtitle: "A dos aplicativos (GTK e Qt) e a monoespaçada (terminal, código)"
        SetRow {
            icon: "font"; label: "Usar também no shell"; description: "O shell usa agora: " + (Settings.fontUi || "padrão") + " · " + (Settings.fontMono || "padrão")
            UiButton { text: "Usar"; kind: "ghost"; onClicked: { Settings.fontUi = SysTheme.cur.font || ""; Settings.fontMono = SysTheme.cur.mono || "" } }
        }
        SetExpander {
            icon: "textBox"; label: "Escolher as fontes"; description: (SysTheme.cur.font || "Adwaita Sans") + " · " + (SysTheme.cur.mono || "Adwaita Mono")
            lazy: Component {
                SetBlock {
                    sub: true
                    OptionsForm {
                        width: parent.width
                        schema: [
                            { key: "font", label: "Fonte dos aplicativos", icon: "font", type: "font" },
                            { key: "fontSize", label: "Tamanho", icon: "textSize", type: "slider", from: 8, to: 18, suffix: " pt" },
                            { key: "mono", label: "Fonte monoespaçada", icon: "keyboard", type: "font" },
                            { key: "monoSize", label: "Tamanho da monoespaçada", icon: "textSize", type: "slider", from: 8, to: 18, suffix: " pt" }
                        ]
                        get: k => SysTheme.cur[k]
                        set: (k, v) => {
                            if (k === "font" || k === "fontSize") SysTheme.setFont(k === "font" ? (v || "Adwaita Sans") : SysTheme.cur.font, k === "fontSize" ? v : SysTheme.cur.fontSize)
                            else SysTheme.setMono(k === "mono" ? (v || "Adwaita Mono") : SysTheme.cur.mono, k === "monoSize" ? v : SysTheme.cur.monoSize)
                        }
                    }
                }
            }
        }
        SetExpander {
            icon: "download"; label: "Baixar fontes"; description: "Do Google Fonts, gratuitas, para ~/.local/share/fonts"
            lazy: Component {
                SetBlock {
                    sub: true
                    Flow {
                        width: parent.width
                        spacing: SetK.sm
                        Repeater {
                            model: SysTheme.fontSuggestions
                            delegate: Rectangle {
                                id: ft
                                required property var modelData
                                property bool have: SysTheme.hasFont(modelData.family)
                                width: (parent.width - SetK.sm) / 2; height: 60; radius: 12
                                color: fm.containsMouse && !have ? Theme.cardHi : Theme.track
                                border.width: 0
                                Column {
                                    anchors { left: parent.left; leftMargin: 12; right: act.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    spacing: 2
                                    // instalada: o nome ja aparece na propria fonte
                                    UiText { width: parent.width; elide: Text.ElideRight; text: ft.modelData.family; color: Theme.text; font.pixelSize: 15; font.family: ft.have ? ft.modelData.family : Theme.font; font.weight: Font.DemiBold }
                                    UiText { width: parent.width; elide: Text.ElideRight; text: ft.modelData.tag; color: Theme.muted; font.pixelSize: 11 }
                                }
                                Rectangle {
                                    id: act
                                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                    width: 30; height: 30; radius: 15
                                    color: ft.have ? Theme.tint(0.18) : (fm.containsMouse ? Theme.accent : Theme.cardHi)
                                    UiIcon { anchors.centerIn: parent; name: ft.have ? "check" : "download"; size: 15; color: ft.have ? Theme.accent : (fm.containsMouse ? Theme.accentText : Theme.text) }
                                }
                                MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; enabled: !ft.have && SysTheme.busy === ""; cursorShape: Qt.PointingHandCursor
                                    onClicked: SysTheme.download(ft.modelData.family, () => ft.have = SysTheme.hasFont(ft.modelData.family)) }
                            }
                        }
                    }
                    Row {
                        spacing: SetK.sm
                        UiField { id: gf; width: 280; placeholderText: "Outra do Google Fonts (ex.: Quicksand)"; onAccepted: if (text.trim() !== "") SysTheme.download(text.trim()) }
                        UiButton { icon: "download"; text: "Baixar"; kind: "accent"; enabled: gf.text.trim() !== "" && SysTheme.busy === ""; onClicked: SysTheme.download(gf.text.trim()) }
                    }
                }
            }
        }
    }

    // ---- cursor ----
    SetSection {
        title: "Cursor"; icon: "cursorMove"
        subtitle: "Tema e tamanho do ponteiro; vale na hora e continua ao reiniciar"
        SetChoice {
            label: ""
            style: "tiles"; columns: 4; thumbHeight: 52
            options: SysTheme.cursors.map(c => [c.name, c.label, "", c.previews])
            value: SysTheme.cur.cursor
            onPicked: v => SysTheme.setCursor(v, SysTheme.cur.cursorSize || 24)
            thumb: Item {
                id: ct
                property var opt
                property bool on
                property bool hovered
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Repeater {
                        model: ct.opt ? Array.from(ct.opt[3] ?? []).slice(0, 4) : []
                        delegate: Image { required property var modelData; width: 26; height: 26; sourceSize: Qt.size(52, 52); source: "file://" + modelData; fillMode: Image.PreserveAspectFit; smooth: true; asynchronous: true }
                    }
                }
            }
        }
        SetChoice {
            icon: "resize"; label: "Tamanho"
            options: [[16, "16"], [20, "20"], [24, "24"], [32, "32"], [40, "40"], [48, "48"], [64, "64"]]
            value: SysTheme.cur.cursorSize ?? 24
            onPicked: v => SysTheme.setCursor(SysTheme.cur.cursor || "Adwaita", v)
        }
        SetRow {
            enabled: Settings.sysCursor !== ""
            icon: "cog"; label: "O shell cuida do cursor"; description: Settings.sysCursor !== "" ? "Desligue para voltar ao que o seu Hyprland define (vale ao reiniciar a sessão)" : "Desligado: vale o cursor do seu Hyprland. Escolha um tema acima para o shell cuidar de novo"
            checked: Settings.sysCursor !== ""
            onToggled: on => { if (!on) Settings.sysCursor = "" }
        }
        SetExpander {
            icon: "download"; label: "Baixar mais temas"
            lazy: Component { Downloads { list: SysTheme.cursorPkgs } }
        }
    }

    // ---- icones: dos aplicativos (tema instalado) e do Arquivos (desenho proprio) ----
    SetSection {
        title: "Ícones"; icon: "apps"
        subtitle: "Apps GTK e Qt, launcher, dock, bandeja e o gerenciador Arquivos"
        SetChoice {
            label: ""
            style: "tiles"; columns: 4; thumbHeight: 64
            options: SysTheme.icons.map(i => [i.name, i.cover === null || i.cover === undefined ? i.label : i.label + " · " + i.cover + "% dos apps", "", i.samples])
            value: SysTheme.cur.icons
            onPicked: v => SysTheme.setIcons(v)
            thumb: Item {
                id: it
                property var opt
                property bool on
                property bool hovered
                Grid {
                    anchors.centerIn: parent
                    columns: 5; spacing: 4
                    Repeater {
                        model: it.opt ? Array.from(it.opt[3] ?? []).slice(0, 10) : []
                        delegate: Image { required property var modelData; width: 24; height: 24; sourceSize: Qt.size(48, 48); source: "file://" + modelData; asynchronous: true; smooth: true }
                    }
                }
            }
        }
        SetRow { visible: !SysTheme.loaded; icon: "search"; label: "Procurando os temas instalados…" }
        SetExpander {
            icon: "download"; label: "Baixar mais temas"
            lazy: Component { Downloads { list: SysTheme.iconPkgs } }
        }
        SetChoice {
            icon: "folderOpen"; label: "Ícones do Arquivos"; style: "tiles"
            description: "Os três primeiros são desenho próprio, nas cores do tema e das pastas"
            options: [["layers", "Camadas", "folder"], ["flat", "Plano", "folder"], ["line", "Contorno", "folder"], ["system", "Do sistema", "folder"]]
            value: Settings.filesIconStyle
            onPicked: v => Settings.filesIconStyle = v
            thumb: Component {
                Item {
                    id: th
                    property var opt
                    property bool on
                    property bool hovered
                    readonly property string st: opt ? opt[0] : "layers"
                    readonly property bool light: Settings.themeModeEff === "light"
                    function url(s) { return "data:image/svg+xml;utf8," + encodeURIComponent(s) }
                    function col(c) { return "" + Qt.rgba(c.r, c.g, c.b, 1) }
                    function mixc(a, t) { return col(Qt.tint(Theme.card, Qt.rgba(a.r, a.g, a.b, t))) }
                    // previa com o mesmo desenho do app (shapes.js): uma pasta e uma folha de codigo
                    Row {
                        anchors.centerIn: parent
                        spacing: 10
                        Image {
                            width: 52; height: 52; sourceSize: Qt.size(52, 52)
                            source: th.st === "system" ? Icons.path("folder") : th.url(Shapes.folder(th.st, th.col(Theme.accent), th.light, false, 52))
                        }
                        Item {
                            width: 52; height: 52
                            Image {
                                anchors.fill: parent; sourceSize: Qt.size(52, 52)
                                source: th.st === "system" ? Icons.path("text-x-python", "text-x-generic")
                                    : th.url(Shapes.sheet(th.st, th.mixc(Theme.text, 0.15), th.mixc(Theme.text, 0.32), th.col(Theme.muted), false, 52))
                            }
                            Text {
                                visible: th.st !== "system"
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.top; anchors.verticalCenterOffset: 31
                                text: String.fromCodePoint(0xF0320); font.family: Ico.family; font.pixelSize: 22
                                color: Qt.hsla(0.58, 0.55, th.light ? 0.4 : 0.72, 1)
                            }
                        }
                    }
                }
            }
        }
    }
}
