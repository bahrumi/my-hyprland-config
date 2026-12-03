// Menu de energia: tela cheia com o fundo da tela de bloqueio (wallpaper desfocado e escurecido), foto, saudacao e as acoes.
// Teclado: setas/Tab escolhem (grade de ate 4 colunas), Enter confirma, letras (B S H L T R F D) vao direto, Esc fecha.
// Sair/Reiniciar/Desligar pedem confirmacao: contagem de 3 s (clique de novo = agora; Esc ou clique fora = cancela).
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import qs.config
import qs.services
import qs.ui

Scope {
    id: root
    readonly property bool open: Power.menuOpen
    // o fundo e sempre escuro: no tema claro o destaque e escuro demais para o contorno da escolha e o anel da contagem
    readonly property bool lightTheme: Settings.themeOn && Settings.themeModeEff === "light"
    property bool alive: false
    onOpenChanged: {
        if (open) { SystemGuard.refreshWarnings(); closeTimer.stop(); Settings.launcherOpen = false; Settings.wpPickerOpen = false; Settings.homeOpen = false; alive = true }
        else closeTimer.restart()
    }
    Timer { id: closeTimer; interval: Motion.durationOf("power", true) + 120; onTriggered: root.alive = false }

    // sempre mapeada (1x1 px e sem conteudo quando fechada): mapear uma janela na hora de abrir travava a interface ~70 ms
    LazyLoader {
        active: true

        PanelWindow {

            screen: Quickshell.screens[0]   // tela principal: a moldura que abre este painel fica nela (sem isso nasceria na tela em foco)
            id: win
            anchors { left: true; top: true; right: root.alive; bottom: root.alive }   // fechada: volta a 1x1 logo depois da saida (o blur do Hyprland cobre a janela toda)
            implicitWidth: 1; implicitHeight: 1
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "mine-power"   // regra do Hyprland: sem animacao propria (o fundo e a animacao sao daqui)
            mask: Region { item: root.open ? catcher : null }

            readonly property var anim: Settings.animOf("power")
            property real p: 0   // 0 = fechado, 1 = aberto (segue a curva escolhida em Animacoes)
            Component.onCompleted: { p = Qt.binding(() => root.open ? 1 : 0); contentItem.visible = Qt.binding(() => root.alive) }
            Behavior on p { id: pB; MotionAnim { use: "power"; out: pB.targetValue < 0.5 } }

            property int sel: 0
            readonly property int cols: Power.actions.length > 5 ? 4 : Power.actions.length
            property string pending: ""     // acao esperando a contagem
            property real count: 0          // 0..1 da contagem
            onVisibleChanged: if (!visible) pending = ""
            Connections { target: root; function onOpenChanged() { if (!root.open) win.pending = ""; else win.sel = 0 } }

            function act(i) {
                const a = Power.actions[i]
                sel = i
                if (!a.confirm || Settings.powerConfirm <= 0) { pending = ""; Power.run(a.id); return }
                if (pending === a.id) { pending = ""; Power.run(a.id); return }   // segundo clique: agora
                pending = a.id
                countAnim.restart()
            }
            NumberAnimation {
                id: countAnim
                target: win; property: "count"; from: 0; to: 1; duration: Settings.powerConfirm * 1000
                onFinished: if (win.pending !== "") { const id = win.pending; win.pending = ""; Power.run(id) }
            }
            onPendingChanged: if (pending === "") { countAnim.stop(); count = 0 }

            // tempo ligado
            FileView { id: upf; path: "/proc/uptime" }
            Timer { interval: 30000; running: root.open; repeat: true; triggeredOnStart: true; onTriggered: upf.reload() }
            readonly property string uptime: {
                const s = parseFloat(upf.text().split(" ")[0]) || 0
                const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
                return h > 0 ? h + " h " + m + " min" : m + " min"
            }
            SystemClock { id: clk; precision: SystemClock.Minutes }
            readonly property string greet: { const h = clk.date.getHours(); return h < 5 ? "Boa noite" : h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite" }

            // fundo igual ao da tela de bloqueio: wallpaper desfocado que entra focando para desfocado (com um leve recuo),
            // escurecido e com vinheta; fechando, faz o caminho de volta. Mesmo desfoque/escurecimento do bloqueio (Settings.lock*).
            // A imagem fica carregada (a janela vive mapeada) e o tamanho vem da tela, nao da janela: abrir nao recarrega nada
            readonly property real pBg: Math.max(0, Math.min(1, p * 1.6))
            LockBackdrop { anchors.fill: parent; progress: win.pBg; asyncLoad: true; basis: Qt.size(win.screen?.width ?? 1920, win.screen?.height ?? 1080) }
            // clique fora fecha (ou cancela a contagem)
            Rectangle {
                id: catcher
                anchors.fill: parent
                color: "transparent"
                MouseArea { anchors.fill: parent; onClicked: { if (win.pending !== "") win.pending = ""; else Power.menuOpen = false } }
            }

            Item {
                id: stage
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => {
                    const n = Power.actions.length
                    if (e.key === Qt.Key_Escape) { if (win.pending !== "") win.pending = ""; else Power.menuOpen = false }
                    else if (e.key === Qt.Key_Up) { win.pending = ""; if (win.sel - win.cols >= 0) win.sel -= win.cols }
                    else if (e.key === Qt.Key_Down) { win.pending = ""; if (win.sel + win.cols < n) win.sel += win.cols }
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab || (e.key === Qt.Key_Tab && (e.modifiers & Qt.ShiftModifier))) { win.pending = ""; win.sel = (win.sel + n - 1) % n }
                    else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) { win.pending = ""; win.sel = (win.sel + 1) % n }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.act(win.sel)
                    else {
                        const i = Power.actions.findIndex(a => a.key === e.text.toUpperCase())
                        if (i >= 0) win.act(i); else return
                    }
                    e.accepted = true
                }

                Column {
                    id: col
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: (1 - win.p) * 40
                    opacity: Math.max(0, Math.min(1, win.p * 1.5))
                    spacing: 34

                    // foto + saudacao
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 12
                        Avatar {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: 104; ring: 3
                            scale: 0.85 + 0.15 * win.p
                        }
                        UiText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.greet + ", " + Profile.name
                            color: "white"; font.pixelSize: 26; font.weight: Font.Bold
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6
                            UiIcon { name: "clock"; size: 14; color: Qt.rgba(1, 1, 1, 0.7); anchors.verticalCenter: parent.verticalCenter }
                            UiText { text: "Ligado há " + win.uptime; color: Qt.rgba(1, 1, 1, 0.7); font.pixelSize: 13; font.features: { "tnum": 1 }; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }

                    // acoes
                    Grid {
                        anchors.horizontalCenter: parent.horizontalCenter
                        columns: win.cols
                        spacing: 14
                        Repeater {
                            model: Power.actions
                            delegate: Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property bool cur: win.sel === index
                                readonly property bool waiting: win.pending === modelData.id
                                readonly property bool danger: modelData.id === "poweroff"
                                readonly property color tone: danger ? Theme.danger : Theme.accent
                                readonly property color ringTone: root.lightTheme ? Qt.lighter(tone, 1.7) : tone
                                width: 124; height: 140

                                // entrada em cascata: cada botao entra um pouco depois do anterior, com a mesma curva
                                property real k: 0
                                Behavior on k { id: kB; MotionAnim { use: "power"; out: kB.targetValue < 0.5 } }
                                Timer { interval: 40 + cell.index * 45; running: root.open; onTriggered: cell.k = 1 }
                                Connections { target: root; function onOpenChanged() { if (!root.open) cell.k = 0 } }

                                Rectangle {
                                    id: card
                                    width: parent.width; height: parent.height
                                    y: (1 - cell.k) * 36 - (cm.containsMouse || cell.cur ? 4 : 0)
                                    opacity: Math.max(0, Math.min(1, cell.k * 1.6))
                                    scale: (cm.pressed ? 0.96 : 1) * (0.9 + 0.1 * cell.k)
                                    Behavior on y { enabled: cell.k >= 1; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    radius: 26
                                    color: cell.waiting ? Qt.rgba(cell.ringTone.r, cell.ringTone.g, cell.ringTone.b, 0.28)
                                        : (cell.cur || cm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                                    border.width: cell.cur || cell.waiting ? 2 : 0
                                    border.color: cell.ringTone
                                    GlassRim { anchors.fill: parent; z: 100; visible: !cell.cur && !cell.waiting && strength > 0.01; radius: parent.radius }
                                    Behavior on color { ColorAnimation { duration: 140 } }

                                    // icone (com o anel da contagem em volta)
                                    Item {
                                        id: ic
                                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 20 }
                                        width: 60; height: 60
                                        Rectangle {
                                            anchors.fill: parent; radius: 30
                                            color: cell.cur || cm.containsMouse || cell.waiting ? cell.tone : Qt.rgba(1, 1, 1, 0.1)
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                        }
                                        UiIcon {
                                            anchors.centerIn: parent
                                            name: cell.modelData.icon; size: 28
                                            color: cell.cur || cm.containsMouse || cell.waiting ? Theme.accentText : "white"
                                        }
                                        // anel da contagem: desenhado na GPU (o Canvas repintava na CPU a cada quadro)
                                        Shape {
                                            id: ringC
                                            anchors.fill: parent; anchors.margins: -6
                                            visible: cell.waiting
                                            preferredRendererType: Shape.CurveRenderer
                                            readonly property real v: cell.waiting ? win.count : 0
                                            readonly property real rr: width / 2 - 2
                                            ShapePath {
                                                strokeColor: Qt.rgba(1, 1, 1, 0.18); strokeWidth: 3; fillColor: "transparent"
                                                PathAngleArc { centerX: ringC.width / 2; centerY: ringC.height / 2; radiusX: ringC.rr; radiusY: ringC.rr; startAngle: 0; sweepAngle: 360 }
                                            }
                                            ShapePath {
                                                strokeColor: cell.ringTone; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                                PathAngleArc { centerX: ringC.width / 2; centerY: ringC.height / 2; radiusX: ringC.rr; radiusY: ringC.rr; startAngle: -90; sweepAngle: 360 * (1 - ringC.v) }
                                            }
                                        }
                                    }
                                    UiText {
                                        anchors { horizontalCenter: parent.horizontalCenter; top: ic.bottom; topMargin: 12 }
                                        text: cell.waiting ? Math.max(1, Math.ceil(Settings.powerConfirm * (1 - win.count))) + " s" : cell.modelData.label
                                        color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                                    }
                                    Rectangle {   // atalho de teclado
                                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
                                        width: 22; height: 20; radius: 6
                                        color: Qt.rgba(1, 1, 1, 0.08)
                                        UiText { anchors.centerIn: parent; text: cell.modelData.key; color: Qt.rgba(1, 1, 1, 0.7); font.pixelSize: 11; font.weight: Font.Bold }
                                    }
                                    MouseArea {
                                        id: cm
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: if (win.pending === "") win.sel = cell.index
                                        onClicked: win.act(cell.index)
                                    }
                                }
                            }
                        }
                    }

                    // avisos: download em andamento / gerenciador de pacotes rodando
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10
                        visible: SystemGuard.warnDl || SystemGuard.warnPkg
                        Repeater {
                            model: [{ on: SystemGuard.warnDl, icon: "download", text: "Pode haver um download em andamento" }, { on: SystemGuard.warnPkg, icon: "package", text: "O gerenciador de pacotes está rodando" }]
                            delegate: Rectangle {
                                required property var modelData
                                visible: modelData.on
                                width: chipRow.implicitWidth + 24; height: 34; radius: 17
                                color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.28)
                                border.width: 1; border.color: Theme.danger
                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent; spacing: 8
                                    UiIcon { name: modelData.icon; size: 16; color: "white"; anchors.verticalCenter: parent.verticalCenter }
                                    UiText { text: modelData.text; color: "white"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                        }
                    }

                    // dica / confirmacao
                    UiText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property var pa: Power.actions.find(a => a.id === win.pending)
                        text: pa ? pa.verb + "… clique de novo para agora · Esc cancela" : "← ↑ ↓ → escolhe · Enter confirma · Esc fecha"
                        color: pa ? "white" : Qt.rgba(1, 1, 1, 0.7)
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
