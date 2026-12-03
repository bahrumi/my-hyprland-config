// Aba "Conexao": conexao atual (cabo ou Wi-Fi) e redes Wi-Fi ao alcance (conectar, senha, desconectar).
import Quickshell
import Quickshell.Networking
import QtQuick
import qs.config
import qs.services
import qs.ui

HomeScroll {
    id: pg
    property var home
    property var askFor: null      // rede protegida esperando a senha
    readonly property var wired: home.wiredDev
    readonly property var wifi: home.wifiDev
    // sinal em degraus de 20 % e nome no empate: a lista nao pula a cada leitura da varredura
    readonly property var nets: home.wifiNets.slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (Math.round(b.signalStrength * 5) - Math.round(a.signalStrength * 5)) || String(a.name).localeCompare(String(b.name)))
    property string forgetting: ""     // rede esperando a confirmacao de "esquecer"

    Component.onCompleted: { if (wifi && Networking.wifiEnabled) wifi.scannerEnabled = true; home.netDetails() }
    Component.onDestruction: if (wifi) wifi.scannerEnabled = false

    function sigIcon(s) { return s > 0.75 ? "wifi4" : (s > 0.5 ? "wifi3" : (s > 0.25 ? "wifi2" : "wifi1")) }

    // ---- conexao atual ----
    HomeCard {
        id: cur
        width: pg.width; height: 126
        title: "Conexão atual"; icon: "link"
        readonly property bool viaWired: !!pg.wired && pg.wired.connected
        readonly property var dev: viaWired ? pg.wired : (pg.home.wifiCur ? pg.wifi : null)
        Rectangle {
            id: ci
            width: 40; height: 40; radius: 12
            color: cur.dev ? Theme.accent : Theme.track
            UiIcon { anchors.centerIn: parent; name: cur.viaWired ? "ethernet" : (cur.dev ? "wifi" : "wifiOff"); size: 20; color: cur.dev ? Theme.accentText : Theme.muted }
        }
        Column {
            anchors { left: ci.right; leftMargin: 12; verticalCenter: ci.verticalCenter }
            width: Math.max(80, cur.width - 28 - ci.width - 12 - 120)
            spacing: 2
            UiText {
                width: parent.width; elide: Text.ElideRight
                text: !cur.dev ? "Sem conexão" : (cur.viaWired ? "Cabo · " + cur.dev.name : pg.home.wifiCur.name)
                color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold
            }
            UiText {
                width: parent.width; elide: Text.ElideRight
                text: !cur.dev ? "Conecte um cabo ou escolha uma rede abaixo" : ((pg.home.ips[cur.dev.name] ?? "sem IP") + (cur.viaWired && cur.dev.linkSpeed ? " · " + cur.dev.linkSpeed + " Mb/s" : "") + (!cur.viaWired && pg.home.wifiCur ? " · sinal " + Math.round(pg.home.wifiCur.signalStrength * 100) + "%" : ""))
                color: Theme.muted; font.pixelSize: 12
            }
            UiText {
                width: parent.width; elide: Text.ElideRight
                visible: !!cur.dev && (pg.home.gateway !== "" || pg.home.pubIp !== "")
                text: (pg.home.gateway !== "" ? "Gateway " + pg.home.gateway : "") + (pg.home.gateway !== "" && pg.home.pubIp !== "" ? " · " : "") + (pg.home.pubIp !== "" ? "IP público " + pg.home.pubIp : "")
                color: Theme.muted; font.pixelSize: 12
            }
        }
        UiButton {   // rede aberta conectada: pode pedir login (portal cativo)
            visible: !!cur.dev && !cur.viaWired && !!pg.home.wifiCur && pg.home.wifiCur.security === WifiSecurityType.Open
            anchors { right: parent.right; rightMargin: 4; verticalCenter: ci.verticalCenter }
            icon: "web"; text: "Abrir portal"; kind: "ghost"
            onClicked: Quickshell.execDetached(["xdg-open", "http://nmcheck.gnome.org/"])
        }
    }

    // ---- Wi-Fi ----
    HomeCard {
        width: pg.width
        height: wcol.implicitHeight + 60
        title: "Wi-Fi"; icon: "wifi"
        headerRight: [
            UiButton { icon: "cog"; kind: "ghost"; onClicked: AppCmds.run("network") },
            UiButton {
                visible: !!pg.wifi && Networking.wifiEnabled
                icon: "refresh"; kind: "ghost"
                onClicked: { pg.wifi.scannerEnabled = false; pg.wifi.scannerEnabled = true }
            },
            UiSwitch {
                visible: !!pg.wifi
                checked: Networking.wifiEnabled
                onToggled: on => Networking.wifiEnabled = on
            }
        ]
        Column {
            id: wcol
            width: parent.width
            spacing: 4
            UiText {
                visible: !pg.wifi || !Networking.wifiEnabled || pg.nets.length === 0
                height: 30; verticalAlignment: Text.AlignVCenter
                text: !pg.wifi ? "Nenhuma placa Wi-Fi neste computador." : (!Networking.wifiEnabled ? "O Wi-Fi está desligado." : "Procurando redes…")
                color: Theme.muted; font.pixelSize: 13
            }
            Repeater {
                model: ScriptModel { values: pg.wifi && Networking.wifiEnabled ? pg.nets : [] }
                delegate: Column {
                    id: nr
                    required property var modelData
                    readonly property bool secure: modelData.security !== WifiSecurityType.Open
                    readonly property bool asking: pg.askFor === modelData
                    readonly property bool forgetAsk: pg.forgetting !== "" && pg.forgetting === modelData.name
                    width: wcol.width
                    spacing: 6
                    Rectangle {
                        width: parent.width; height: 42; radius: 12
                        color: nr.modelData.connected ? Theme.tint(0.16) : (nm.containsMouse ? Theme.cardHi : "transparent")
                        UiIcon { id: si; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: pg.sigIcon(nr.modelData.signalStrength); size: 18; color: nr.modelData.connected ? Theme.accent : Theme.text }
                        Column {
                            anchors { left: si.right; leftMargin: 10; right: acts.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            UiText { width: parent.width; text: nr.modelData.name; color: Theme.text; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight }
                            UiText {
                                width: parent.width
                                text: (nr.modelData.connected ? "Conectado" : (nr.modelData.stateChanging ? "Conectando…" : (nr.modelData.known ? "Salva" : (nr.secure ? "Protegida" : "Aberta")))) + " · " + Math.round(nr.modelData.signalStrength * 100) + "%"
                                color: Theme.muted; font.pixelSize: 11
                            }
                        }
                        MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true }
                        Row {
                            id: acts
                            anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            UiIcon { visible: nr.secure && !fg.visible && !nr.forgetAsk; anchors.verticalCenter: parent.verticalCenter; name: "lock"; size: 13; color: Theme.muted }
                            UiButton { id: fg; visible: nr.modelData.known && !nr.modelData.connected && !nr.forgetAsk; icon: "trash"; kind: "ghost"; onClicked: pg.forgetting = nr.modelData.name }
                            UiText { visible: nr.forgetAsk; anchors.verticalCenter: parent.verticalCenter; text: "Esquecer a senha?"; color: Theme.danger; font.pixelSize: 12 }
                            UiButton { visible: nr.forgetAsk; text: "Esquecer rede"; kind: "danger"; onClicked: { pg.forgetting = ""; nr.modelData.forget() } }
                            UiButton { visible: nr.forgetAsk; text: "Cancelar"; kind: "ghost"; onClicked: pg.forgetting = "" }
                            UiButton {
                                id: act
                                visible: !nr.forgetAsk
                                enabled: !nr.modelData.stateChanging
                                text: nr.modelData.stateChanging ? "Conectando…" : (nr.modelData.connected ? "Desconectar" : "Conectar")
                                kind: nr.modelData.connected ? "normal" : "accent"
                                onClicked: {
                                    if (nr.modelData.connected) nr.modelData.disconnect()
                                    else if (nr.modelData.known || !nr.secure) nr.modelData.connect()
                                    else pg.askFor = nr.asking ? null : nr.modelData
                                }
                            }
                        }
                    }
                    Row {
                        visible: nr.asking
                        spacing: 6
                        leftPadding: 38
                        UiField {
                            id: pw
                            width: wcol.width - 38 - 6 - okBtn.width
                            echoMode: TextInput.Password
                            placeholderText: "Senha de " + nr.modelData.name + " (mínimo de 8 caracteres)"
                            onVisibleChanged: if (visible) forceActiveFocus()
                            onAccepted: if (okBtn.enabled) okBtn.clicked()
                        }
                        UiButton { id: okBtn; icon: "check"; kind: "accent"; enabled: pw.text.length >= 8; onClicked: { nr.modelData.connectWithPsk(pw.text); pw.text = ""; pg.askFor = null } }
                    }
                }
            }
        }
    }
}
