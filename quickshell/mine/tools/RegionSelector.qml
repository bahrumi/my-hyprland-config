// Seletor de area do shell (Capture.qml): a tela congelada, escurecida fora da selecao. Arrastar escolhe uma area
// (retangulo ou circulo); clicar numa janela escolhe a janela inteira (ela acende ao passar o mouse); opcionais: linhas-guia
// no cursor e o contorno de todas as janelas. Embaixo: a acao (Copiar, Texto, Traduzir, Anotar, Buscar, Gravar), a forma e "Tela inteira".
// Teclas: 1-6 trocam a acao, C alterna circulo, Enter/Espaco = tela inteira, Esc cancela.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Shapes
import qs.config
import qs.services
import qs.ui

Scope {
    LazyLoader {
        active: Capture.open

        PanelWindow {
            id: win
            anchors { left: true; right: true; top: true; bottom: true }
            color: "black"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "mine-region"

            screen: Quickshell.screens.find(s => s.name === Capture.monitor) ?? null
            readonly property var mon: Hyprland.monitors.values.find(m => m.name === Capture.monitor) ?? null
            Connections {
                target: Quickshell
                function onScreensChanged() { if (!Quickshell.screens.some(s => s.name === Capture.monitor)) Capture.close() }
            }
            function submit(x, y, w, h) {
                const left = Math.max(0, x), top = Math.max(0, y)
                const right = Math.min(width, x + w), bottom = Math.min(height, y + h)
                if (right > left && bottom > top)
                    Capture.run(left, top, right - left, bottom - top, width, height)
            }
            property point a: Qt.point(-1, -1)
            property point b: Qt.point(-1, -1)
            property bool dragging: false
            property bool rmb: false
            property real mx: -1
            property real my: -1
            readonly property rect sel: dragging || (a.x >= 0 && b.x >= 0) ? Qt.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y)) : Qt.rect(0, 0, 0, 0)
            readonly property bool hasSel: sel.width > 6 && sel.height > 6
            // A geometria em coordenadas locais serve tanto para o realce quanto para a selecao.
            readonly property var windows: {
                if (!mon?.activeWorkspace) return []
                const list = []
                for (const top of Hyprland.toplevels.values) {
                    const o = top.lastIpcObject
                    if (!o?.at || !o.size || o.hidden || o.workspace?.id !== mon.activeWorkspace.id) continue
                    list.push({ rect: Qt.rect(o.at[0] - mon.x, o.at[1] - mon.y, o.size[0], o.size[1]),
                        floating: !!o.floating, order: o.focusHistoryID >= 0 ? o.focusHistoryID : Infinity })
                }
                return list.sort((a, b) => Number(b.floating) - Number(a.floating) || a.order - b.order)
            }
            readonly property var winRect: {
                if (dragging || mx < 0) return null
                for (const item of windows) {
                    const r = item.rect
                    if (mx >= r.x && my >= r.y && mx < r.x + r.width && my < r.y + r.height) return r
                }
                return null
            }
            readonly property rect shown: hasSel ? sel : (winRect ?? Qt.rect(0, 0, 0, 0))
            readonly property bool any: shown.width > 0
            property real k: 0
            Component.onCompleted: k = 1
            Behavior on k { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Image {
                anchors.fill: parent
                source: Capture.frozen !== "" ? "file://" + Capture.frozen + "?" + Date.now() : ""
                cache: false
                smooth: true
            }
            // escuro fora da selecao (4 faixas)
            readonly property color dimC: Qt.rgba(0, 0, 0, 0.45 * k)
            Rectangle { x: 0; y: 0; width: parent.width; height: win.any ? win.shown.y : parent.height; color: win.dimC }
            Rectangle { visible: win.any; x: 0; y: win.shown.y + win.shown.height; width: parent.width; height: parent.height - y; color: win.dimC }
            Rectangle { visible: win.any; x: 0; y: win.shown.y; width: win.shown.x; height: win.shown.height; color: win.dimC }
            Rectangle { visible: win.any; x: win.shown.x + win.shown.width; y: win.shown.y; width: parent.width - x; height: win.shown.height; color: win.dimC }
            // contorno fino de cada janela do workspace (Configuracoes > Ferramentas > Avancado)
            Repeater {
                model: Settings.regionOutlines ? win.windows : []
                delegate: Rectangle {
                    required property var modelData
                    x: modelData.rect.x; y: modelData.rect.y
                    width: modelData.rect.width; height: modelData.rect.height
                    radius: 6; color: "transparent"
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.4 * win.k)
                }
            }
            // contorno (retangulo ou circulo)
            Rectangle {
                visible: win.any
                x: win.shown.x; y: win.shown.y; width: win.shown.width; height: win.shown.height
                color: "transparent"
                readonly property bool elliptical: Capture.shape === "circle" && Capture.action !== "record"
                radius: 6
                border.width: elliptical ? 0 : 2; border.color: Theme.accent
                Shape {
                    id: ellipse
                    anchors.fill: parent; visible: parent.elliptical
                    ShapePath {
                        strokeWidth: 2; strokeColor: Theme.accent; fillColor: "transparent"
                        PathAngleArc {
                            centerX: ellipse.width / 2; centerY: ellipse.height / 2
                            radiusX: Math.max(0, centerX - 1); radiusY: Math.max(0, centerY - 1)
                            startAngle: 0; sweepAngle: 360
                        }
                    }
                }
                Rectangle {
                    visible: win.hasSel
                    anchors { left: parent.left; bottom: parent.top; bottomMargin: 6 }
                    width: szT.implicitWidth + 12; height: 22; radius: 7; color: Theme.accent
                    UiText { id: szT; anchors.centerIn: parent; text: Math.round(win.sel.width) + " × " + Math.round(win.sel.height); color: Theme.accentText; font.pixelSize: 11; font.features: { "tnum": 1 }; font.weight: Font.Bold }
                }
            }
            // linhas-guia (Configuracoes > Ferramentas > Avancado)
            readonly property bool guides: Settings.regionAimLines && !dragging && mx >= 0
            Rectangle { visible: win.guides; x: win.mx; y: 0; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.35) }
            Rectangle { visible: win.guides; x: 0; y: win.my; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.35) }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.CrossCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPositionChanged: m => { win.mx = m.x; win.my = m.y; if (win.dragging) win.b = Qt.point(m.x, m.y) }
                onPressed: m => {
                    // botao direito: cancela, ou (em "Copiar") arrasta/clica e abre no editor de anotacao
                    win.rmb = m.button === Qt.RightButton
                    if (win.rmb && Capture.action !== "copy") { win.rmb = false; Capture.close(); return }
                    win.a = Qt.point(m.x, m.y); win.b = win.a; win.dragging = true }
                onReleased: m => {
                    if (!win.dragging) return
                    win.dragging = false
                    win.b = Qt.point(m.x, m.y)
                    if (win.rmb) { win.rmb = false; if (win.hasSel || win.winRect) Capture.action = "annotate"; else { Capture.close(); return } }
                    if (win.hasSel) win.submit(win.sel.x, win.sel.y, win.sel.width, win.sel.height)
                    else if (win.winRect) { const r = win.winRect; win.submit(r.x, r.y, r.width, r.height) }
                    else { win.a = Qt.point(-1, -1); win.b = win.a }
                }
            }

            // ---- barra de acoes ----
            Rectangle {
                id: bar
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 40 - (1 - win.k) * 30 }
                width: barRow.implicitWidth + 16; height: 52; radius: 26
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.94)
                border.width: 1; border.color: Theme.border
                opacity: win.k
                HoverHandler { id: barHover }
                Row {
                    id: barRow
                    anchors.centerIn: parent
                    spacing: 4
                    Repeater {
                        model: Capture.actions
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool on: Capture.action === modelData.id
                            height: 38; width: ar.implicitWidth + 22; radius: 19
                            color: on ? Theme.accent : (am.containsMouse ? Theme.cardHi : "transparent")
                            Behavior on color { ColorAnimation { duration: 140 } }
                            scale: am.pressed ? 0.97 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            Row {
                                id: ar
                                anchors.centerIn: parent
                                spacing: 6
                                UiIcon { name: modelData.icon; size: 15; color: parent.parent.on ? Theme.accentText : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                UiText { text: modelData.label; color: parent.parent.on ? Theme.accentText : Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                                UiText { text: index + 1; color: parent.parent.on ? Theme.accentText : Theme.muted; opacity: 0.7; font.pixelSize: 11; font.features: { "tnum": 1 }; anchors.verticalCenter: parent.verticalCenter }   // tecla da acao
                            }
                            MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Capture.action = modelData.id }
                        }
                    }
                    Rectangle { width: 1; height: 26; color: Theme.border; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        visible: Capture.action !== "record"
                        height: 38; width: 38; radius: 19
                        color: Capture.shape === "circle" ? Theme.tint(0.16) : (cm.containsMouse ? Theme.cardHi : "transparent")
                        UiIcon { anchors.centerIn: parent; name: Capture.shape === "circle" ? "target" : "frame"; size: 16; color: Theme.text }
                        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Capture.shape = Capture.shape === "circle" ? "rect" : "circle" }
                    }
                    Rectangle {
                        height: 38; width: fr.implicitWidth + 22; radius: 19
                        color: fm.containsMouse ? Theme.cardHi : "transparent"
                        Row { id: fr; anchors.centerIn: parent; spacing: 6
                            UiIcon { name: "fullscreen"; size: 15; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                            UiText { text: "Tela inteira"; color: Theme.text; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } }
                        MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.submit(0, 0, win.width, win.height) }
                    }
                }
            }
            UiText {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: bar.top; bottomMargin: 10 }
                opacity: win.k * 0.9
                text: (Capture.actions.find(x => x.id === Capture.action) ?? {}).hint + "  ·  arraste uma área ou clique numa janela  ·  Esc cancela"
                color: "white"; font.pixelSize: 12
                style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.6)
            }

            Item {
                focus: true
                Keys.onEscapePressed: Capture.close()
                Keys.onPressed: e => {
                    const n = e.key - Qt.Key_1
                    if (n >= 0 && n < Capture.actions.length) { Capture.action = Capture.actions[n].id; e.accepted = true }
                    else if (e.key === Qt.Key_C && Capture.action !== "record") { Capture.shape = Capture.shape === "circle" ? "rect" : "circle"; e.accepted = true }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { win.submit(0, 0, win.width, win.height); e.accepted = true }
                }
            }
        }
    }
}
