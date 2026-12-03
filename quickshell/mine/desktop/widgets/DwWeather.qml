// Widget de clima (Weather.qml). 1x1: icone e temperatura; 2x1: agora + detalhes; 3x1: + proximas horas;
// 2x2/3x2: agora em cima e previsao (horas ou dias) embaixo. opts.show escolhe o que vai na previsao.
// Uma composicao so: a Serena (CalmWeather); a coluna estreita (1x2, 1x3) usa a simples (plainC).
import Quickshell
import QtQuick
import qs.config
import qs.desktop
import qs.services
import qs.ui

Item {
    id: w
    property int cols: 2
    property int rows: 1
    property var opts: ({})
    property color fg: Theme.text
    property color dim: Theme.muted
    property color ac: Theme.accent
    property color ac2: Theme.tertiary            // cor companheira (o DeskView passa a do tom escolhido)
    property color cont: Theme.primaryContainer
    property color contInk: Theme.primaryContainerInk
    property bool bare: false
    property var comp: ({})                       // composicao vinda do cartao (caixas internas, selos, destaque)
    function o(k) { return DeskState.opt({ type: "weather", opts: w.opts }, k) }
    Component.onCompleted: Weather.use()
    Component.onDestruction: Weather.release()

    readonly property var n: Weather.now
    readonly property string show: { const s = o("show"); return s === "tiles" ? "hours" : s !== "auto" ? s : (rows > 1 ? "hours" : (cols >= 3 ? "hours" : "now")) }
    function t(v) { return v === undefined || v === null ? "—" : Math.round(v) + "°" }
    readonly property var loc: Qt.locale("pt_BR")
    // ---- composicao ----
    readonly property bool narrow: cols === 1 && rows > 1
    readonly property string lk: narrow ? "plain" : "calm"   // uma composicao so (Sereno); a coluna estreita usa a simples
    readonly property real pad: -1
    readonly property color acc: ac
    readonly property string nowIcon: Weather.icon(n.code, n.day)

    // sem dados
    Column {
        visible: !Weather.ready
        anchors.centerIn: parent
        spacing: 6
        UiIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Weather.error ? "wCloudy" : "refresh"; size: 26; color: w.dim
            RotationAnimation on rotation { running: Weather.busy && !Weather.ready && w.visible; from: 0; to: 360; duration: 1200; loops: Animation.Infinite } }
        UiText { visible: w.cols > 1; anchors.horizontalCenter: parent.horizontalCenter; width: w.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            text: Weather.error ? Weather.error : (Weather.busy ? "Buscando o clima…" : "Sem dados do clima. Confira a cidade nas opções."); color: w.dim; font.pixelSize: 12 }
    }


    Loader {
        anchors.fill: parent
        active: Weather.ready
        sourceComponent: w.lk === "calm" ? calmC : plainC
    }
    Component { id: calmC; CalmWeather { host: w } }
    // falha ao atualizar com dados antigos na tela: avisa dentro do widget e quando funcionou pela ultima vez
    UiText {
        visible: Weather.ready && Weather.error !== "" && w.cols > 1
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6 }
        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; maximumLineCount: 1
        text: "Sem conexão · atualizado às " + Qt.formatDateTime(Weather.updated, "HH:mm")
        color: w.dim; font.pixelSize: 11
    }



    // ---- atual ----
    Component {
        id: plainC
        Item {
            // ---- estreito (1x2: agora e max/min; 1x3: + proximos dias): modos fixos, sem opcoes de conteudo ----
            Column {
                visible: Weather.ready && w.narrow
                anchors.fill: parent
                spacing: 3
                ShapeIcon { anchors.horizontalCenter: parent.horizontalCenter; shape: "cookie12"; icon: Weather.icon(w.n.code, w.n.day); size: 48; padding: 10; color: w.ac; iconColor: Theme.accentText }
                UiText { anchors.horizontalCenter: parent.horizontalCenter; text: w.t(w.n.temp); color: w.fg; font.pixelSize: 30; font.weight: Font.Bold; font.features: { "tnum": 1 } }
                UiText { anchors.horizontalCenter: parent.horizontalCenter; width: w.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: Weather.describe(w.n.code); color: w.fg; font.pixelSize: 12; font.weight: Font.Medium }
                UiText { anchors.horizontalCenter: parent.horizontalCenter; text: Weather.days.length ? "↑ " + w.t(Weather.days[0].max) + "  ↓ " + w.t(Weather.days[0].min) : ""; color: w.dim; font.pixelSize: 11; font.features: { "tnum": 1 } }
                UiText { anchors.horizontalCenter: parent.horizontalCenter; width: w.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: Weather.place; color: w.dim; font.pixelSize: 11 }
                Repeater {
                    model: w.rows >= 3 ? Weather.days.slice(1, 3) : []
                    delegate: Row {
                        required property var modelData
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6
                        UiText { anchors.verticalCenter: parent.verticalCenter; text: w.loc.dayName(modelData.date.getDay(), Locale.ShortFormat).replace(".", ""); color: w.dim; font.pixelSize: 11; font.weight: Font.DemiBold }
                        UiIcon { anchors.verticalCenter: parent.verticalCenter; name: Weather.icon(modelData.code, true); size: 18; color: w.ac }
                        UiText { anchors.verticalCenter: parent.verticalCenter; text: w.t(modelData.max) + " " + w.t(modelData.min); color: w.fg; font.pixelSize: 11; font.features: { "tnum": 1 } }
                    }
                }
            }
        }
    }
}
