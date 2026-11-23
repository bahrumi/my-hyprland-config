// Pagina "Aplicativos" (kit Set*): resumo (abre a janela Aplicativos, AppsWindow.qml: apps, pacotes, instalar, atualizacoes),
// programas ao iniciar, aplicativos padrao e webapps. Estado e comandos em Apps.qml; so roda com a pagina aberta.
import Quickshell
import QtQuick
import "apps/files/shapes.js" as Shapes

SetPage {
    id: page
    title: "Aplicativos"
    subtitle: "Gerenciador de apps, o que abre ao iniciar e aplicativos padrão"
    Component.onCompleted: { Apps.use(); Apps.loadStartup(); Webapps.refresh() }
    Component.onDestruction: Apps.release()

    // ---- resumo ----
    SetSection {
        title: "Resumo"; icon: "apps"
        SetRow {
            icon: "package"
            label: Apps.loaded ? (Apps.apps.length === 1 ? "1 app instalado" : Apps.apps.length.toLocaleString(Qt.locale("pt_BR"), "f", 0) + " apps instalados") : Apps.listErr ? "Não consegui ler os apps" : "Lendo os apps…"
            description: (Apps.pkgs > 0 ? (Apps.pkgs === 1 ? "1 pacote" : Apps.pkgs.toLocaleString(Qt.locale("pt_BR"), "f", 0) + " pacotes") + " · " : "") + (Apps.listErr && !Apps.loaded ? "abra a janela Aplicativos para tentar de novo" : "instalar, remover e atualizar na janela Aplicativos")
            UiButton { icon: "apps"; text: "Abrir Aplicativos"; kind: "accent"; onClicked: Apps.openWindow("apps") }
        }
        SetRow {
            icon: "refresh"
            label: {
                const u = SystemGuard.updates
                return SystemGuard.checking ? "Verificando atualizações…" : u < 0 ? "Atualizações indisponíveis: falta o checkupdates (pacman-contrib)" : u === 0 ? "Tudo em dia" : u + (u === 1 ? " atualização pendente" : " atualizações pendentes")
            }
            description: "Veja a lista e atualize tudo na aba Atualizações"
            UiButton { text: "Verificar agora"; kind: "ghost"; enabled: !SystemGuard.checking; onClicked: SystemGuard.checkUpdates() }
            UiButton { icon: "download"; text: "Ver atualizações"; onClicked: Apps.openWindow("updates") }
        }
        SetRow { visible: Apps.dry; icon: "info"; label: "Modo de teste"; description: "Nenhum comando é executado de verdade; só aparece o que rodaria" }
    }

    // ---- arquivos (gerenciador do shell, apps/files) ----
    SetSection {
        title: "Arquivos"; icon: "folder"
        subtitle: "O gerenciador de arquivos do shell"
        SetChoice {
            icon: "folderOpen"; label: "Estilo dos ícones"; style: "tiles"
            description: "Os três primeiros seguem as cores do tema e as cores de pasta; o ícone do app no dock acompanha"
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
                            source: th.st === "system" ? Icons.path("folder") : th.url(Shapes.folder(th.st, th.col(Theme.accent), th.light, false))
                        }
                        Item {
                            width: 52; height: 52
                            Image {
                                anchors.fill: parent; sourceSize: Qt.size(52, 52)
                                source: th.st === "system" ? Icons.path("text-x-python", "text-x-generic")
                                    : th.url(Shapes.sheet(th.st, th.mixc(Theme.text, 0.15), th.mixc(Theme.text, 0.32), th.col(Theme.muted), false))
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
        SetRow {
            icon: "openNew"; label: "Abrir o Arquivos"; description: "Também pelo dock e pelo launcher"
            UiButton { icon: "folderOpen"; text: "Abrir"; onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/mine/apps/files/arquivos"]) }
        }
    }

    // ---- ao iniciar ----
    SetSection {
        title: "Ao iniciar"; icon: "rocket"
        subtitle: "Comandos do Hyprland e programas da pasta autostart que abrem ao entrar na sessão"
        Repeater {
            model: Settings.list(Settings.hyprAutostart)
            delegate: SetRow {
                required property string modelData
                required property int index
                icon: "play"; label: modelData
                UiButton { icon: "trash"; kind: "danger"; onClicked: { const l = Settings.list(Settings.hyprAutostart); l.splice(index, 1); Settings.hyprAutostart = l } }
            }
        }
        SetRow {
            visible: Settings.list(Settings.hyprAutostart).length === 0 && Apps.startup.filter(s => !s.system).length === 0
            icon: "info"; label: Apps.startupLoaded ? "Nenhum programa ao iniciar" : "Lendo os programas…"
            description: Apps.startupLoaded ? "Use Novo comando abaixo para escolher o primeiro" : ""
        }
        SetRow {
            visible: Apps.startupErr; icon: "info"; label: "Não deu para mudar esse programa"
            description: "A pasta autostart não aceitou a alteração; confira as permissões e tente de novo"
            UiButton { text: "Tentar de novo"; kind: "ghost"; onClicked: Apps.loadStartup() }
        }
        SetRow {
            icon: "plus"; label: "Novo comando"
            CmdField { id: asF; fieldWidth: 220; placeholderText: "ex.: discord --start-minimized"; onAccepted: asB.clicked() }
            UiButton { id: asB; icon: "plus"; text: "Adicionar"; kind: "accent"; onClicked: { const c = asF.text.trim(); if (!c) return; Settings.hyprAutostart = (Settings.list(Settings.hyprAutostart)).concat([c]); asF.text = "" } }
            below: CmdBelow { f: asF }
        }
        Repeater {
            model: Apps.startup.filter(s => !s.system)
            delegate: SetRow {
                required property var modelData
                icon: "rocket"; label: modelData.name; description: modelData.comment || modelData.exec
                checked: modelData.enabled
                onToggled: on => Apps.setStartup(modelData.file, on)
            }
        }
        SetExpander {
            icon: "cog"; label: "Do sistema"; description: "Só leitura: vêm de /etc/xdg/autostart, são de pacotes (" + Apps.startup.filter(s => s.system).length.toLocaleString(Qt.locale("pt_BR"), "f", 0) + ")"
            lazy: Component {
                SetBlock {
                    sub: true
                    Repeater {
                        model: Apps.startup.filter(s => s.system)
                        delegate: Column {
                            required property var modelData
                            width: parent.width
                            spacing: 1
                            UiText { width: parent.width; elide: Text.ElideRight; text: modelData.name; color: Theme.text; font.pixelSize: 13 }
                            UiText { width: parent.width; elide: Text.ElideRight; text: modelData.exec; color: Theme.muted; font.pixelSize: 11 }
                        }
                    }
                }
            }
        }
    }

    // ---- apps padrao ----
    SetSection {
        title: "Aplicativos padrão"; icon: "apps"
        subtitle: "O que abre ao configurar rede, Bluetooth, volume etc.; vazio usa o padrão mostrado"
        Repeater {
            model: AppCmds.items
            delegate: SetRow {
                id: ar
                required property var modelData
                icon: modelData.icon; label: modelData.label
                CmdField {
                    id: cf
                    text: (Settings.appCmds || ({}))[ar.modelData.id] || ""
                    placeholderText: ar.modelData.def
                    onCommitted: AppCmds.set(ar.modelData.id, text)
                }
                below: CmdBelow { f: cf }
            }
        }
    }

    // ---- webapps ----
    SetSection {
        title: "Webapps"; icon: "web"
        subtitle: "Cada site vira um aplicativo sem abas, também no launcher"
        Repeater {
            model: Webapps.apps
            delegate: SetRow {
                id: wr
                required property var modelData
                icon: "web"; label: modelData.name; description: modelData.url
                UiButton { icon: "play"; kind: "ghost"; onClicked: Quickshell.execDetached(["gtk-launch", "shell-webapp-" + wr.modelData.id]) }
                UiButton { icon: "trash"; kind: "danger"; onClicked: Webapps.remove(wr.modelData.id) }
            }
        }
        SetRow {
            icon: "plus"; label: "Novo webapp"; description: Webapps.msg !== "" ? Webapps.msg : (Webapps.apps.length === 0 ? "Nenhum webapp ainda. Digite um endereço; separe vários por espaço" : "Separe vários endereços por espaço")
            UiField { id: waF; width: 220; placeholderText: "web.whatsapp.com"; onAccepted: waB.clicked() }
            UiButton { id: waB; icon: "plus"; text: Webapps.busy ? "Criando…" : "Criar"; kind: "accent"; enabled: !Webapps.busy; onClicked: { Webapps.add(waF.text); waF.text = "" } }
        }
    }
}
