// Pagina "Bluetooth" (kit Set*): ligar o adaptador, dispositivos pareados e procurar novos. Usa a API Quickshell.Bluetooth, como o
// painel Inicio. Busca de dispositivos so com a pagina visivel (para sozinha em 30 s). Modo de teste (SysAct.dry): so loga.
// Veio de Rede e Bluetooth.
import Quickshell
import Quickshell.Bluetooth
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Bluetooth"
    subtitle: "Dispositivos pareados e novos dispositivos"
    readonly property bool live: !indexOnly && visible && Settings.settingsOpen
    onLiveChanged: { if (live) SysAct.check(); else stopOwnedScan() }
    Component.onDestruction: stopOwnedScan()

    // linha de lista: icone, nome, estado e botoes no fim

    component ListRow: Item {
        id: lr
        property string icon
        property string title
        property string desc
        property bool active: false
        property int extra: 0           // altura a mais embaixo (campo de senha)
        default property alias trailing: tr.data
        property alias below: bl.data
        width: parent ? parent.width : 300
        height: SetK.rowH - 4 + extra
        Rectangle {
            width: parent.width; height: SetK.rowH - 8; radius: SetK.innerRadius
            color: lr.active ? Theme.tint(0.14) : (hv.hovered ? Theme.cardHi : "transparent")
            HoverHandler { id: hv }
            UiIcon { id: ic; anchors { left: parent.left; leftMargin: SetK.md; verticalCenter: parent.verticalCenter } name: lr.icon; size: 20; color: lr.active ? Theme.accent : Theme.text }
            Column {
                anchors { left: ic.right; leftMargin: SetK.md; right: tr.left; rightMargin: SetK.sm; verticalCenter: parent.verticalCenter }
                spacing: 2
                UiText { width: parent.width; elide: Text.ElideRight; text: lr.title; color: Theme.text; font.pixelSize: SetK.fRow; font.weight: Font.Medium }
                UiText { width: parent.width; elide: Text.ElideRight; text: lr.desc; color: Theme.muted; font.pixelSize: SetK.fDesc }
            }
            Row { id: tr; anchors { right: parent.right; rightMargin: SetK.sm; verticalCenter: parent.verticalCenter } spacing: SetK.xs }
        }
        Item { id: bl; y: SetK.rowH - 8; width: parent.width; height: lr.extra }
    }

    // ================= Bluetooth =================
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDevs: bt ? bt.devices.values : []
    readonly property var paired: btDevs.filter(d => d.paired || d.bonded).sort((a, b) => (b.connected - a.connected) || (b.batteryAvailable - a.batteryAvailable))
    readonly property var found: btDevs.filter(d => !d.paired && !d.bonded && d.name)
    function devDesc(d) {
        return (d.pairing ? "Pareando…" : d.connected ? "Conectado" : d.paired ? "Pareado" : d.address) + (d.batteryAvailable ? " · bateria " + Math.round(d.battery * 100) + " %" : "")
    }
    // procurar: so com a pagina visivel; para sozinho em 30 s
    property var scanAdapter: null
    function stopOwnedScan() {
        if (scanAdapter?.discovering) scanAdapter.discovering = false
        scanAdapter = null
    }
    function scanToggle() {
        if (!bt) return
        if (bt.discovering) { bt.discovering = false; scanAdapter = null; return }
        scanAdapter = bt
        bt.discovering = true
    }
    onBtChanged: if (scanAdapter && scanAdapter !== bt) stopOwnedScan()
    Connections {
        target: page.scanAdapter
        function onDiscoveringChanged() { if (!page.scanAdapter?.discovering) page.scanAdapter = null }
    }
    Timer { id: scanT; interval: 30000; running: page.live && !!page.scanAdapter && page.scanAdapter.discovering; onTriggered: page.stopOwnedScan() }

    SetSection {
        title: "Bluetooth"; icon: "bluetooth"
        subtitle: !page.bt ? "Nenhum adaptador Bluetooth" : !page.bt.enabled ? "Desligado" : (page.paired.length === 0 ? "Nenhum dispositivo pareado" : page.paired.filter(d => d.connected).length + " de " + page.paired.length + (page.paired.length === 1 ? " conectado" : " conectados"))
        SetRow {
            visible: !!page.bt
            icon: "bluetooth"; label: "Bluetooth"; description: "Ligar ou desligar o adaptador"
            checked: !!page.bt && page.bt.enabled
            onToggled: on => { if (page.bt && SysAct.real("bluetooth: " + (on ? "ligar" : "desligar"))) page.bt.enabled = on }
        }
        SetRow {
            visible: !page.bt; icon: "info"; label: "Bluetooth indisponível"
            description: SysAct.jobState === "err" && SysAct.jobTitle === "Ligar Bluetooth" ? SysAct.jobFriendly : "O Bluetooth está desligado no sistema."
            UiButton { icon: "bluetooth"; text: SysAct.busy && SysAct.jobTitle === "Ligar Bluetooth" ? "Ligando…" : "Ligar Bluetooth"; kind: "accent"; enabled: !SysAct.busy; onClicked: SysAct.runJob("Ligar Bluetooth", ["pkexec", "systemctl", "enable", "--now", "bluetooth"]) }
            below: DetailsLine { cmd: "systemctl enable --now bluetooth  (precisa do pacote bluez)" }
        }
        SetBlock {
            visible: !!page.bt && page.bt.enabled
            UiText { visible: page.paired.length === 0; width: parent.width; text: "Nenhum dispositivo pareado. Use Procurar dispositivos, logo abaixo."; color: Theme.muted; font.pixelSize: SetK.fDesc }
            ListView {
                id: pl
                width: parent.width
                height: Math.min(contentHeight, 300)
                visible: page.paired.length > 0
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                model: ScriptModel { values: page.paired; objectProp: "address" }
                delegate: ListRow {
                    id: pr
                    required property var modelData
                    width: pl.width
                    icon: Ico.device(modelData.icon); title: modelData.name || modelData.address
                    desc: page.devDesc(modelData); active: modelData.connected
                    UiButton { icon: "trash"; kind: "ghost"; onClicked: { if (SysAct.real("bluetooth: remover " + pr.modelData.address)) pr.modelData.forget() } }
                    UiButton {
                        text: pr.modelData.connected ? "Desconectar" : "Conectar"; kind: pr.modelData.connected ? "normal" : "accent"
                        onClicked: { if (SysAct.real("bluetooth: " + (pr.modelData.connected ? "desconectar " : "conectar ") + pr.modelData.address)) { if (pr.modelData.connected) pr.modelData.disconnect(); else pr.modelData.connect() } }
                    }
                }
            }
        }
    }
    SetSection {
        visible: !!page.bt && page.bt.enabled
        title: "Novos dispositivos"; icon: "devices"
        subtitle: page.scanAdapter?.discovering ? "Procurando por perto por até 30 segundos" : page.bt?.discovering ? "Outro aplicativo está procurando dispositivos" : "Procure dispositivos próximos para parear"
        SetRow {
            icon: page.bt && page.bt.discovering ? "refresh" : "search"; label: "Procurar dispositivos"
            description: page.bt && page.bt.discovering ? "Deixe o aparelho em modo de pareamento" : "Gasta o rádio do Bluetooth; use só para parear"
            UiButton { icon: page.bt && page.bt.discovering ? "close" : "search"; text: page.bt && page.bt.discovering ? "Parar" : "Procurar"; kind: page.bt && page.bt.discovering ? "normal" : "accent"; onClicked: page.scanToggle() }
        }
        SetRow { visible: !!page.bt && page.bt.discovering && page.found.length === 0; sub: true; icon: "info"; label: "Nada por perto ainda"; description: "Deixe o aparelho em modo de pareamento e espere alguns segundos" }
        SetBlock {
            visible: page.found.length > 0
            ListView {
                id: fl
                width: parent.width
                height: Math.min(contentHeight, 260)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                model: ScriptModel { values: page.found; objectProp: "address" }
                delegate: ListRow {
                    id: fr
                    required property var modelData
                    width: fl.width
                    icon: Ico.device(modelData.icon); title: modelData.name; desc: page.devDesc(modelData)
                    UiButton { text: "Parear"; kind: "accent"; enabled: !fr.modelData.pairing; onClicked: { if (SysAct.real("bluetooth: parear " + fr.modelData.address)) { fr.modelData.trusted = true; fr.modelData.pair() } } }
                }
            }
        }
    }
}
