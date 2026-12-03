// Aba "Bluetooth": ligar/desligar, dispositivos pareados (conectar/desconectar) e busca de novos (parear).
import Quickshell
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

HomeScroll {
    id: pg
    property var home
    readonly property var bt: home.bt
    readonly property var paired: home.btDevs.filter(d => d.paired || d.bonded).sort((a, b) => (b.connected || b.batteryAvailable) - (a.connected || a.batteryAvailable))
    readonly property var found: home.btDevs.filter(d => !d.paired && !d.bonded && d.name)

    // abriu a aba: liga a busca; saiu: desliga (BlueZ gasta radio buscando)
    Component.onCompleted: if (bt && bt.enabled) bt.discovering = true
    Component.onDestruction: if (bt && bt.discovering) bt.discovering = false


    component DevRow: Rectangle {
        id: dr
        property var dev
        property string action
        property bool canForget: false
        signal act()
        property bool confirming: false   // "esquecer" esperando confirmacao
        property bool wait: false         // acao pedida, esperando o BlueZ responder
        function doing(t) { return t === "Conectar" ? "Conectando…" : t === "Desconectar" ? "Desconectando…" : t === "Parear" ? "Pareando…" : t }
        Timer { id: waitT; interval: 8000; onTriggered: dr.wait = false }
        Connections { target: dr.dev; function onConnectedChanged() { dr.wait = false } }
        width: parent ? parent.width : 100; height: 44; radius: 12
        color: dev && dev.connected ? Theme.tint(0.16) : (dm.containsMouse ? Theme.cardHi : "transparent")
        UiIcon { id: di; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: Ico.device(dr.dev ? dr.dev.icon : ""); size: 18; color: dr.dev && dr.dev.connected ? Theme.accent : Theme.text }
        Column {
            anchors { left: di.right; leftMargin: 10; right: acts.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            UiText { width: parent.width; text: dr.dev ? (dr.dev.name || dr.dev.address) : ""; color: Theme.text; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight }
            UiText {
                width: parent.width
                text: !dr.dev ? "" : (dr.dev.pairing ? "Pareando…" : (dr.dev.connected ? "Conectado" : (dr.dev.paired ? "Pareado" : dr.dev.address)))
                    + (dr.dev && dr.dev.batteryAvailable ? " · bateria " + Math.round(dr.dev.battery * 100) + "%" : "")
                color: Theme.muted; font.pixelSize: 11
            }
        }
        MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true }
        Row {
            id: acts
            anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
            spacing: 4
            UiButton { visible: dr.canForget && !dr.confirming; icon: "trash"; kind: "ghost"; onClicked: dr.confirming = true }
            UiText { visible: dr.confirming; anchors.verticalCenter: parent.verticalCenter; text: "Esquecer o dispositivo?"; color: Theme.danger; font.pixelSize: 12 }
            UiButton { visible: dr.confirming; text: "Esquecer"; kind: "danger"; onClicked: { dr.confirming = false; dr.dev.forget() } }
            UiButton { visible: dr.confirming; text: "Cancelar"; kind: "ghost"; onClicked: dr.confirming = false }
            UiButton {
                visible: !dr.confirming
                enabled: !dr.wait && !(dr.dev && dr.dev.pairing)
                text: dr.wait ? dr.doing(dr.action) : dr.action
                kind: dr.dev && dr.dev.connected ? "normal" : "accent"
                onClicked: { dr.wait = true; waitT.restart(); dr.act() }
            }
        }
    }

    HomeCard {
        width: pg.width
        height: pcol.implicitHeight + 60
        title: "Dispositivos"; icon: "bluetooth"
        headerRight: [
            UiButton { icon: "cog"; kind: "ghost"; onClicked: AppCmds.run("bluetooth") },
            UiSwitch {
                visible: !!pg.bt
                checked: !!pg.bt && pg.bt.enabled
                onToggled: on => pg.bt.enabled = on
            }
        ]
        Column {
            id: pcol
            width: parent.width
            spacing: 4
            UiText {
                visible: !pg.bt || !pg.bt.enabled || pg.paired.length === 0
                width: parent.width; wrapMode: Text.WordWrap
                topPadding: 6; bottomPadding: 6
                text: !pg.bt ? "O Bluetooth está desligado no sistema." : (!pg.bt.enabled ? "O Bluetooth está desligado." : "Nenhum dispositivo pareado.")
                color: Theme.muted; font.pixelSize: 13
            }
            Row {
                visible: !pg.bt
                spacing: 6
                UiButton { icon: "bluetooth"; text: SysAct.busy && SysAct.jobTitle === "Ligar Bluetooth" ? "Ligando…" : "Ligar Bluetooth"; kind: "accent"; enabled: !SysAct.busy; onClicked: SysAct.runJob("Ligar Bluetooth", ["pkexec", "systemctl", "enable", "--now", "bluetooth"]) }
                UiText { visible: SysAct.jobState === "err" && SysAct.jobTitle === "Ligar Bluetooth"; anchors.verticalCenter: parent.verticalCenter; text: SysAct.jobFriendly; color: Theme.danger; font.pixelSize: SetK.fDesc }
            }
            DetailsLine { visible: !pg.bt; cmd: "systemctl enable --now bluetooth  (precisa do pacote bluez)" }
            Repeater {
                model: ScriptModel { values: pg.bt && pg.bt.enabled ? pg.paired : [] }
                delegate: DevRow {
                    required property var modelData
                    dev: modelData
                    canForget: true
                    action: modelData.connected ? "Desconectar" : "Conectar"
                    onAct: modelData.connected ? modelData.disconnect() : modelData.connect()
                }
            }
        }
    }

    HomeCard {
        visible: !!pg.bt && pg.bt.enabled
        width: pg.width
        height: fcol.implicitHeight + 60
        title: "Procurar novos"; icon: "devices"
        headerRight: [
            UiButton {
                icon: pg.bt && pg.bt.discovering ? "close" : "search"
                text: pg.bt && pg.bt.discovering ? "Parar" : "Procurar"
                kind: pg.bt && pg.bt.discovering ? "normal" : "accent"
                onClicked: pg.bt.discovering = !pg.bt.discovering
            }
        ]
        Column {
            id: fcol
            width: parent.width
            spacing: 4
            UiText {
                visible: pg.found.length === 0
                height: 30; verticalAlignment: Text.AlignVCenter
                text: pg.bt && pg.bt.discovering ? "Procurando dispositivos por perto…" : "Clique em Procurar para achar dispositivos novos."
                color: Theme.muted; font.pixelSize: 13
            }
            Repeater {
                model: ScriptModel { values: pg.found }
                delegate: DevRow {
                    required property var modelData
                    dev: modelData
                    action: "Parear"
                    onAct: { modelData.trusted = true; modelData.pair() }
                }
            }
        }
    }
}
