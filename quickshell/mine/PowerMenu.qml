// Menu de sessão. A mesma seleção atende ao mouse, às setas e aos atalhos por letra.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

Scope {
    id: root
    readonly property bool open: Power.menuOpen
    readonly property var motion: Motion.of("power", !open)
    property bool expanded: false
    onOpenChanged: {
        if (open) {
            shrink.stop()
            expanded = true
            win.sel = 0
            actionsView.contentY = 0
            Settings.launcherOpen = false
            Settings.wpPickerOpen = false
            Settings.homeOpen = false
            SystemGuard.refreshWarnings()
            stage.forceActiveFocus()
        } else {
            win.pending = ""
            shrink.restart()
        }
    }
    Timer { id: shrink; interval: Math.max(1, root.motion.duration + 32); onTriggered: root.expanded = false }

    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        anchors { left: true; top: true; right: root.expanded; bottom: root.expanded }
        implicitWidth: 1; implicitHeight: 1
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "mine-power"
        mask: root.open ? null : noInput
        Region { id: noInput }

        property int sel: 0
        readonly property int cols: sheet.width >= 448 ? 2 : 1
        property string pending: ""
        property int secondsLeft: 0
        property int confirmMs: 0
        function act(i) {
            if (!root.open) return
            const a = Power.actions[i]
            if (!a) return
            sel = i
            if (!a.confirm || Settings.powerConfirm <= 0 || pending === a.id) {
                pending = ""
                Power.run(a.id)
                return
            }
            confirmMs = Settings.powerConfirm * 1000
            secondsLeft = Math.ceil(confirmMs / 1000)
            pending = a.id
            confirmTimer.restart()
            secondsTick.restart()
        }
        onPendingChanged: if (pending === "") { confirmTimer.stop(); secondsTick.stop() }
        Timer {
            id: confirmTimer
            interval: Math.max(1, win.confirmMs)
            onTriggered: {
                if (!root.open || !win.pending) return
                const id = win.pending
                win.pending = ""
                Power.run(id)
            }
        }
        Timer {
            id: secondsTick; interval: 1000; repeat: true
            onTriggered: { win.secondsLeft = Math.max(1, win.secondsLeft - 1); if (win.secondsLeft === 1) stop() }
        }
        onSelChanged: {
            const item = choices.itemAt(sel)
            if (!item) return
            if (item.y < actionsView.contentY) actionsView.contentY = item.y
            else if (item.y + item.height > actionsView.contentY + actionsView.height)
                actionsView.contentY = item.y + item.height - actionsView.height
        }

        FileView { id: uptimeFile; path: "/proc/uptime" }
        Timer { interval: 30000; running: root.open; repeat: true; triggeredOnStart: true; onTriggered: uptimeFile.reload() }
        readonly property string uptime: {
            const s = parseFloat(uptimeFile.text()) || 0
            const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
            return (h ? h + " h " : "") + m + " min"
        }
        SystemClock { id: clk; enabled: root.open; precision: SystemClock.Minutes }
        readonly property string greeting: {
            const h = clk.date.getHours()
            return h < 5 || h >= 18 ? "Boa noite" : h < 12 ? "Bom dia" : "Boa tarde"
        }

        Item {
            id: stage
            anchors.fill: parent
            visible: root.expanded
            focus: true
            Keys.onPressed: e => {
                if (!root.open) return
                const n = Power.actions.length
                if (e.key === Qt.Key_Escape) {
                    if (win.pending) win.pending = ""
                    else Power.menuOpen = false
                } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) {
                    win.pending = ""
                    if (e.key === Qt.Key_Up && win.sel >= win.cols) win.sel -= win.cols
                    if (e.key === Qt.Key_Down && Math.floor(win.sel / win.cols) < Math.ceil(n / win.cols) - 1)
                        win.sel = Math.min(n - 1, win.sel + win.cols)
                } else if ([Qt.Key_Left, Qt.Key_Backtab, Qt.Key_Tab, Qt.Key_Right].includes(e.key)) {
                    win.pending = ""
                    const back = e.key === Qt.Key_Left || e.key === Qt.Key_Backtab || (e.key === Qt.Key_Tab && (e.modifiers & Qt.ShiftModifier))
                    win.sel = (win.sel + n + (back ? -1 : 1)) % n
                } else {
                    const i = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) ? win.sel : Power.actions.findIndex(a => a.key === e.text.toUpperCase())
                    if (i < 0) return
                    if (!e.isAutoRepeat) win.act(i)
                }
                e.accepted = true
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.open ? 0.44 : 0
                Behavior on opacity { OpacityAnimator { duration: root.motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.motion.curve } }
                MouseArea { anchors.fill: parent; onClicked: { if (win.pending) win.pending = ""; else Power.menuOpen = false } }
            }
            Item {
                anchors.centerIn: parent
                width: sheet.width; height: sheet.height
                Rectangle {
                    id: sheet
                    readonly property int pad: width >= 448 ? 24 : 16
                    readonly property real availableHeight: Math.max(96, (win.screen?.height ?? 720) - 32)
                    width: Math.max(120, Math.min(568, (win.screen?.width ?? 1024) - 32))
                    height: body.implicitHeight + 2 * pad
                    y: root.open ? 0 : 14
                    opacity: root.open ? 1 : 0
                    Behavior on y { YAnimator { duration: root.motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.motion.curve } }
                    Behavior on opacity { OpacityAnimator { duration: root.motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.motion.curve } }
                    radius: 24
                    color: Theme.gl(Theme.bg, 1.14)
                    border.color: Qt.tint(Theme.border, Qt.alpha(Theme.text, 0.10))
                    border.width: 1
                    MouseArea { anchors.fill: parent; onClicked: if (win.pending) win.pending = "" }

                    Column {
                        id: body
                        x: sheet.pad; y: sheet.pad
                        width: sheet.width - 2 * sheet.pad
                        spacing: 16
                        Item {
                            id: header
                            width: parent.width; height: 56
                            Avatar { id: avatar; size: 48; ring: 2; anchors.verticalCenter: parent.verticalCenter }
                            Column {
                                anchors { left: avatar.right; leftMargin: 14; right: dismiss.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                spacing: 3
                                UiText {
                                    width: parent.width
                                    text: win.greeting + ", " + Profile.name
                                    textFormat: Text.PlainText; elide: Text.ElideRight
                                    font.family: Theme.fontTitle; font.pixelSize: 22; font.weight: Font.DemiBold; color: Theme.text
                                }
                                UiText { text: "Ligado há " + win.uptime; color: Theme.muted; font.pixelSize: 13; font.features: { "tnum": 1 } }
                            }
                            UiButton { id: dismiss; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; kind: "ghost"; onClicked: Power.menuOpen = false }
                        }
                        Rectangle { id: divider; width: parent.width; height: 1; color: Theme.border }
                        Flickable {
                            id: actionsView
                            width: parent.width
                            height: Math.max(48, Math.min(actions.implicitHeight, sheet.availableHeight - 2 * sheet.pad - header.height - divider.height - hint.height - 3 * body.spacing - (warnings.visible ? warnings.height + body.spacing : 0)))
                            contentWidth: width; contentHeight: actions.implicitHeight
                            clip: true
                            interactive: contentHeight > height
                            boundsBehavior: Flickable.StopAtBounds
                            GridLayout {
                                id: actions
                                width: parent.width
                                columns: win.cols; rowSpacing: 6; columnSpacing: 8
                                Repeater {
                                    id: choices
                                    model: Power.actions
                                    delegate: Rectangle {
                                        id: cell
                                        required property int index
                                        required property var modelData
                                        readonly property bool current: win.sel === index
                                        readonly property bool waiting: win.pending === modelData.id
                                        readonly property color ink: modelData.id === "poweroff" ? Theme.danger : Theme.accent
                                        Layout.fillWidth: true
                                        Layout.columnSpan: index === Power.actions.length - 1 && Power.actions.length % win.cols ? win.cols : 1
                                        Layout.preferredWidth: 1
                                        implicitHeight: 52
                                        radius: 12
                                        color: current || waiting ? Qt.tint(Theme.card, Qt.alpha(ink, mouse.pressed ? 0.22 : 0.12)) : Theme.card
                                        border.width: current || waiting ? 1 : 0
                                        border.color: ink
                                        UiIcon {
                                            id: glyph
                                            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                            name: cell.modelData.icon; size: 20; color: cell.ink
                                        }
                                        UiText {
                                            anchors { left: glyph.right; leftMargin: 12; right: key.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                            text: cell.modelData.label; color: Theme.text
                                            font.pixelSize: 15; font.weight: Font.Medium; elide: Text.ElideRight
                                        }
                                        Rectangle {
                                            id: key
                                            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            width: 22; height: 22; radius: 6
                                            color: "transparent"; border.width: 1; border.color: Qt.alpha(Theme.text, 0.22)
                                            UiText { anchors.centerIn: parent; text: cell.modelData.key; color: Theme.text; font.pixelSize: 11; font.weight: Font.Medium }
                                        }
                                        Item {
                                            id: progress
                                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6; leftMargin: 14; rightMargin: 14 }
                                            height: 2; clip: true; visible: cell.waiting
                                            Rectangle { anchors.fill: parent; radius: 1; color: Qt.alpha(cell.ink, 0.18) }
                                            Rectangle {
                                                width: parent.width; height: parent.height; radius: 1; color: cell.ink
                                                XAnimator on x { running: cell.waiting; from: 0; to: -progress.width; duration: win.confirmMs }
                                            }
                                        }
                                        MouseArea {
                                            id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onPositionChanged: if (root.open && !win.pending) win.sel = cell.index
                                            onClicked: win.act(cell.index)
                                        }
                                    }
                                }
                            }
                        }
                        Column {
                            id: warnings
                            width: parent.width; spacing: 4; visible: SystemGuard.warnDl || SystemGuard.warnPkg
                            Repeater {
                                model: [{ on: SystemGuard.warnDl, text: "Pode haver um download em andamento" }, { on: SystemGuard.warnPkg, text: "O gerenciador de pacotes está rodando" }]
                                delegate: UiText { required property var modelData; visible: modelData.on; width: warnings.width; text: modelData.text; wrapMode: Text.WordWrap; color: Theme.danger; font.pixelSize: 13 }
                            }
                        }
                        UiText {
                            id: hint
                            width: parent.width
                            readonly property var action: Power.actions.find(a => a.id === win.pending)
                            text: action ? action.verb + " em " + win.secondsLeft + " s · Enter antecipa · Esc cancela" : "Setas para escolher · Enter para ativar · Esc para fechar"
                            color: action ? Theme.text : Theme.muted; font.pixelSize: 13; wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }
    }
}
