// Area de trabalho: uma camada acima do wallpaper e abaixo das janelas (so na tela principal), com os widgets (DeskView),
// o menu de clique direito (DeskMenu: adicionar widget no ponto clicado, editar, wallpaper, presets...) e, editando,
// a grade, as guias e o inspetor (opcoes do widget escolhido, as mesmas da pagina Widgets).
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.left
import qs.ui
import qs.wallpaper

Scope {
    id: root
    property var geo: ({})

    PanelWindow {
        id: win
        // tela dos widgets: a primeira da lista Settings.desktopScreens que existir, senao a principal.
        // (varias telas ao mesmo tempo pediriam uma DeskState.area por tela: fica para depois)
        screen: {
            const want = Settings.list(Settings.desktopScreens)
            for (const n of want) { const sc = Quickshell.screens.find(x => x.name === n); if (sc) return sc }
            return Quickshell.screens[0]
        }
        visible: Settings.desktopOn || Settings.desktopMenu
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: DeskState.peek ? WlrLayer.Top : WlrLayer.Bottom
        WlrLayershell.namespace: "mine-desktop"   // regra do Hyprland: blur atras dos cartoes, sem animacao propria
        // teclado so quando precisa: editando, menu aberto ou um widget com campo de texto (notas, tarefas) sob o mouse ou em uso
        WlrLayershell.keyboardFocus: DeskState.typingHere ? WlrKeyboardFocus.Exclusive : DeskState.editing || DeskState.galleryOpen || DeskMenu.open || DeskState.typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        // com o menu ligado, a camada pega a area de trabalho inteira (ela fica abaixo das janelas: so recebe o que
        // cai no fundo); sem menu, so os widgets
        mask: DeskState.editing || Settings.desktopMenu || DeskMenu.open ? null : wmask   // menu aberto pelo atalho (IPC) com o menu desligado: a camada inteira recebe o clique
        Region { id: wmask }
        Component { id: regC; Region {} }
        property var regs: []
        function rebuildMask() {
            for (const r of regs) r.destroy()
            const out = []
            for (let i = 0; i < view.count; i++) { const it = view.itemAt(i); if (it) out.push(regC.createObject(wmask, { item: it })) }
            regs = out
            wmask.regions = out
        }

        // area livre: a tela menos o espaco reservado pelas barras/moldura, com margem
        readonly property real m: 24
        readonly property var z: root.geo && root.geo.zone ? root.geo.zone : ({})
        readonly property rect area: Qt.rect((z.left ?? 0) + m, (z.top ?? 0) + m,
            width - (z.left ?? 0) - (z.right ?? 0) - 2 * m, height - (z.top ?? 0) - (z.bottom ?? 0) - 2 * m)
        onAreaChanged: DeskState.area = area
        onWidthChanged: DeskState.screenSize = Qt.size(width, height)
        onHeightChanged: DeskState.screenSize = Qt.size(width, height)
        Component.onCompleted: { DeskState.area = area; DeskState.screenSize = Qt.size(width, height) }

        // teclado (so editando e sem campo de texto em uso): setas andam uma celula (Shift = tres), Delete apaga, Ctrl+D duplica,
        // Ctrl+Z desfaz, Ctrl+Shift+Z / Ctrl+Y refaz, Esc: fecha a galeria, depois solta a selecao, depois sai da edicao
        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape && DeskMenu.open) { DeskMenu.close(); e.accepted = true; return }   // Esc fecha o menu de clique direito
                if (!DeskState.editing || DeskState.typing) return
                const sh = !!(e.modifiers & Qt.ShiftModifier), ctl = !!(e.modifiers & Qt.ControlModifier)
                const st = sh ? 3 : 1
                const one = DeskState.selected !== "" ? DeskState.selected : (DeskState.selection.length === 1 ? DeskState.selection[0] : "")
                let used = true
                if (e.key === Qt.Key_Escape) {
                    if (DeskState.galleryOpen) DeskState.galleryOpen = false
                    else if (DeskState.selected !== "" || DeskState.selection.length) { DeskState.selected = ""; DeskState.selection = [] }
                    else DeskState.editing = false
                }
                else if (ctl && e.key === Qt.Key_Z) { if (sh) DeskState.redo(); else DeskState.undo() }
                else if (ctl && e.key === Qt.Key_Y) DeskState.redo()
                else if (ctl && e.key === Qt.Key_D) { if (one !== "") DeskState.duplicate(one) }
                else if (e.key === Qt.Key_Left) DeskState.nudge(-st, 0)
                else if (e.key === Qt.Key_Right) DeskState.nudge(st, 0)
                else if (e.key === Qt.Key_Up) DeskState.nudge(0, -st)
                else if (e.key === Qt.Key_Down) DeskState.nudge(0, st)
                else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && DeskState.selection.length) DeskState.removeMany(DeskState.selection.slice())
                else used = false
                if (used) e.accepted = true
            }
        }
        // o teclado volta para a camada ao entrar na edicao, escolher um widget ou fechar a galeria/menu
        Connections {
            target: DeskState
            function onEditingChanged() { if (DeskState.editing) keys.forceActiveFocus() }
            function onSelectedChanged() { if (DeskState.editing) keys.forceActiveFocus() }
            function onGalleryOpenChanged() { if (!DeskState.galleryOpen) keys.forceActiveFocus() }
        }
        Connections { target: DeskMenu; function onOpenChanged() { if (DeskMenu.open) keys.forceActiveFocus() } }

        // fundo: clique direito abre o menu; clique esquerdo fecha menu/inspetor/edicao; editando, arrastar faz a selecao em retangulo
        property rect band: Qt.rect(0, 0, 0, 0)
        property bool banding: false
        function bandSelect(r) {
            const ids = []
            for (let i = 0; i < view.count; i++) {
                const it = view.itemAt(i)
                if (it && !it.dying && it.x < r.x + r.width && it.x + it.width > r.x && it.y < r.y + r.height && it.y + it.height > r.y) ids.push(it.wid)
            }
            DeskState.selected = ""
            DeskState.selection = ids
        }
        MouseArea {
            id: bgArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property real px: 0
            property real py: 0
            property bool swallow: false
            onPressed: m => { px = m.x; py = m.y; swallow = false; keys.forceActiveFocus() }
            onPositionChanged: m => {
                if (!pressed || !DeskState.editing || (m.buttons & Qt.RightButton)) return
                if (!win.banding && Math.abs(m.x - px) + Math.abs(m.y - py) < 8) return
                win.banding = true; swallow = true
                win.band = Qt.rect(Math.min(px, m.x), Math.min(py, m.y), Math.abs(m.x - px), Math.abs(m.y - py))
                win.bandSelect(win.band)
            }
            onReleased: win.banding = false
            onClicked: m => {
                if (swallow) { swallow = false; return }
                if (m.button === Qt.RightButton) { DeskMenu.show(m.x, m.y, ""); return }
                if (DeskMenu.open) { DeskMenu.close(); return }
                if (DeskState.selected !== "" || DeskState.selection.length) { DeskState.selected = ""; DeskState.selection = []; return }
                DeskState.editing = false
            }
        }
        Rectangle {
            visible: win.banding
            x: win.band.x; y: win.band.y; width: win.band.width; height: win.band.height
            radius: 6; color: Theme.tint(0.14); border.width: 1.5; border.color: Theme.accent
        }

        // soltar arquivos no fundo: uma imagem vira wallpaper, o resto vai para a prateleira
        DropArea {
            id: dropA
            anchors.fill: parent
            keys: ["text/uri-list"]
            property var pend: []
            readonly property bool oneImage: pend.length === 1 && /\.(png|jpe?g|webp|bmp|gif)$/i.test(pend[0])
            function pathOf(u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")) }
            onEntered: drag => { pend = Array.from(drag.urls ?? []).map(u => pathOf(u)) }
            onExited: pend = []
            onDropped: drop => {
                const l = Array.from(drop.urls ?? []).map(u => pathOf(u))
                pend = []
                if (!l.length) return
                if (l.length === 1 && /\.(png|jpe?g|webp|bmp|gif)$/i.test(l[0])) Wallpaper.set(l[0])
                else { DropShelf.add(Array.from(drop.urls ?? [])); DropShelf.open = true }   // as urls originais: o add decodifica uma vez so
                drop.accept()
            }
        }
        Rectangle {
            id: dropTip
            anchors.horizontalCenter: parent.horizontalCenter
            y: win.area.y + win.area.height * 0.42
            opacity: dropA.containsDrag ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            width: dropRow.implicitWidth + 44; height: 52; radius: 26
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96)
            border.width: 2; border.color: Theme.accent
            Row {
                id: dropRow
                anchors.centerIn: parent
                spacing: 10
                UiIcon { name: dropA.oneImage ? "wallpaper" : "folder"; size: 20; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                UiText { text: dropA.oneImage ? "Solte para usar como wallpaper" : "Solte para pôr na prateleira"; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
        }

        // as celulas da grade, bem apagadas, so enquanto um widget e arrastado (pintadas uma vez por mudanca de area/tema)
        Canvas {
            id: grid
            anchors.fill: parent
            opacity: DeskState.dragging !== "" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            readonly property var deps: [win.area, DeskState.cellW, DeskState.cellH, Theme.accent]
            onDepsChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"); c.reset()
                c.strokeStyle = Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.34); c.lineWidth = 1   // acento: aparece tambem sobre wallpaper claro
                const g = DeskState.gridIn(win.area), w = DeskState.cellW, h = DeskState.cellH, r = 22
                for (let j = 0; j < g.rows; j++) for (let i = 0; i < g.cols; i++) {
                    const x = Math.round(g.x + i * g.sx) + 0.5, y = Math.round(g.y + j * g.sy) + 0.5
                    c.beginPath(); c.roundedRect(x, y, w - 1, h - 1, r, r); c.stroke()
                }
            }
        }
        property bool guideX: false
        property bool guideY: false
        Rectangle { visible: win.guideX && DeskState.dragging !== ""; x: win.area.x + win.area.width / 2 - 0.75; y: win.area.y; width: 1.5; height: win.area.height; color: Theme.accent; opacity: 0.7 }
        Rectangle { visible: win.guideY && DeskState.dragging !== ""; x: win.area.x; y: win.area.y + win.area.height / 2 - 0.75; width: win.area.width; height: 1.5; color: Theme.accent; opacity: 0.7 }

        DeskView {
            id: view
            anchors.fill: parent
            visible: Settings.desktopOn
            area: win.area
            editable: true
            onCountChanged: Qt.callLater(win.rebuildMask)
            onGuides: (gx, gy) => { win.guideX = gx; win.guideY = gy }
        }

        // ---- inspetor: opcoes do widget escolhido (DeskInspector, so existe com um widget aberto) ----
        Loader {
            id: inspL
            readonly property bool want: DeskState.editing && DeskState.inspOpen && DeskState.find(DeskState.selected) !== null
            active: want
            sourceComponent: DeskInspector { view: view; area: win.area; winW: win.width }
        }

        // ---- menu de clique direito ----
        Item {
            id: menu
            anchors.fill: parent
            visible: DeskMenu.open
            readonly property var w: DeskMenu.wid !== "" ? DeskState.find(DeskMenu.wid) : null
            readonly property var items: {
                const out = []
                if (w) {
                    const nm = DeskState.info(w.type).name
                    out.push({ icon: "tune", label: "Opções de " + nm.toLowerCase(), act: () => { DeskState.editing = true; DeskState.selected = w.id } })
                    out.push({ icon: "cards", label: "Duplicar", act: () => DeskState.duplicate(w.id) })
                    out.push({ icon: "trash", label: "Remover", danger: true, act: () => DeskState.remove(w.id) })
                    out.push({ sep: true })
                }
                out.push({ icon: "plus", label: "Adicionar widget", act: () => DeskState.openGallery(DeskMenu.x, DeskMenu.y) })
                out.push({ icon: "dashboard", label: "Widgets", sub: "widgets" })
                out.push({ icon: DeskState.editing ? "check" : "pencil", label: DeskState.editing ? "Terminar a edição" : "Editar widgets", act: () => { DeskState.editing = !DeskState.editing; DeskState.selected = "" } })
                out.push({ icon: DeskState.locked ? "lockOpen" : "lock", label: DeskState.locked ? "Destravar posições" : "Travar posições", act: () => Settings.desktopLocked = !Settings.desktopLocked })
                out.push({ icon: Settings.desktopOn ? "eyeOff" : "eye", label: Settings.desktopOn ? "Esconder os widgets" : "Mostrar os widgets", act: () => Settings.desktopOn = !Settings.desktopOn })
                out.push({ sep: true })
                out.push({ icon: "palette", label: "Wallpaper e estilo", sub: "wpstyle" })
                out.push({ icon: "wallpaper", label: "Seletor de wallpaper", act: () => Settings.wpPickerOpen = true })
                out.push({ icon: "folder", label: "Prateleira de arquivos" + (DropShelf.files.length ? " (" + DropShelf.files.length + ")" : ""), act: () => DropShelf.open = true })
                out.push({ icon: "layers", label: "Visuais e layouts", sub: "presets" })
                out.push({ sep: true })
                out.push({ icon: "cog", label: "Configurações dos widgets", act: () => { Settings.settingsPage = "desktop"; Settings.settingsOpen = true } })
                return out
            }
            readonly property var subItems: DeskMenu.sub === "widgets" ? [
                    { icon: Settings.desktopLocked ? "lock" : "lockOpen", label: "Travar posições", checked: Settings.desktopLocked, keep: true, act: () => Settings.desktopLocked = !Settings.desktopLocked },
                    { icon: "cursorMove", label: "Arrastar sem editar", checked: Settings.desktopAlwaysDrag, keep: true, act: () => Settings.desktopAlwaysDrag = !Settings.desktopAlwaysDrag },
                    { icon: "layers", label: "Sombra", checked: Settings.desktopShadow, keep: true, act: () => Settings.desktopShadow = !Settings.desktopShadow },
                    { icon: "blur", label: "Desfoque atrás", checked: Settings.desktopBlur, keep: true, act: () => Settings.desktopBlur = !Settings.desktopBlur },
                    { sep: true }, { head: "Ligar ou desligar" }].concat(
                    DeskState.catalog.filter(c => Settings.list(Settings.desktopMenuHidden).indexOf(c.type) < 0).map(c => ({ icon: c.icon, label: c.name, checked: DeskState.hasType(c.type), keep: true, act: () => { Settings.desktopOn = true; DeskState.toggleType(c.type) } })))
                : DeskMenu.sub === "presets" ? (Looks.undoData ? [{ icon: "restore", label: "Desfazer (" + Looks.undoName + ")", act: () => Looks.undo() }] : []).concat(
                    DeskState.all.map(p => ({ icon: p.builtin ? (p.icon || "dashboard") : "layers", label: p.name, checked: DeskState.lastApplied === p.name, act: () => DeskState.apply(p.name) }))) : []
            component MenuList: Rectangle {
                id: ml
                property var entries: []
                property bool isSub: false
                property real w0: 250
                width: w0
                height: mcol.implicitHeight + 12
                radius: 14
                color: Theme.gl(Theme.bg, 1)
                border.width: 1; border.color: Theme.border
                scale: 0.95 + 0.05 * k; opacity: k
                // cresce a partir do ponto do clique (submenu: da borda de onde nasce)
                transformOrigin: isSub ? (menu.toLeft ? Item.Right : Item.Left) : (DeskMenu.x > win.width - width - 8 ? (DeskMenu.y > win.height - height - 8 ? Item.BottomRight : Item.TopRight) : (DeskMenu.y > win.height - height - 8 ? Item.BottomLeft : Item.TopLeft))
                property real k: 0
                Component.onCompleted: k = 1
                Behavior on k { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
                Column {
                    id: mcol
                    x: 6; y: 6; width: parent.width - 12
                    Repeater {
                        model: ml.entries
                        delegate: Item {
                            required property var modelData
                            width: mcol.width
                            height: modelData.sep ? 9 : modelData.head ? 28 : 34
                            Rectangle { visible: !!modelData.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Theme.border }
                            UiText { visible: !!modelData.head; x: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.head ?? ""; color: Theme.muted; font.pixelSize: 12; font.weight: Font.Medium }
                            Rectangle {
                                visible: !modelData.sep && !modelData.head
                                anchors.fill: parent; radius: 9
                                color: im.containsMouse || (modelData.sub && DeskMenu.sub === modelData.sub) ? (modelData.danger ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18) : Theme.cardHi) : "transparent"
                                UiIcon { id: mi; x: 10; anchors.verticalCenter: parent.verticalCenter; name: modelData.icon ?? ""; size: 16; color: modelData.danger ? Theme.danger : Theme.muted }
                                UiText { anchors { left: mi.right; leftMargin: 10; verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 24 } elide: Text.ElideRight
                                    text: modelData.label ?? ""; color: modelData.danger ? Theme.danger : Theme.text; font.pixelSize: 13; font.weight: Font.Normal }
                                UiIcon { visible: !!modelData.sub || !!modelData.checked; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } name: modelData.sub ? "chevRight" : "check"; size: 14; color: modelData.sub ? Theme.muted : Theme.accent }
                                MouseArea {
                                    id: im; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: if (!ml.isSub && modelData.sub) DeskMenu.sub = modelData.sub; else if (!ml.isSub) DeskMenu.sub = ""
                                    onClicked: { if (modelData.sub) { DeskMenu.sub = modelData.sub; return } if (!modelData.keep) DeskMenu.close(); modelData.act() }
                                }
                            }
                        }
                    }
                }
            }
            MenuList {
                id: main
                w0: 290
                entries: menu.items
                x: Math.min(DeskMenu.x, win.width - width - 8)
                y: Math.min(DeskMenu.y, win.height - height - 8)
            }
            readonly property bool wide: DeskMenu.sub === "wpstyle"
            readonly property real subW: wide ? 304 : 250
            readonly property bool toLeft: main.x + main.width + subW + 4 > win.width
            Loader {
                active: DeskMenu.sub !== "" && !menu.wide
                x: menu.toLeft ? main.x - menu.subW - 4 : main.x + main.width + 4
                sourceComponent: MenuList {
                    isSub: true
                    entries: menu.subItems
                    y: Math.max(8, Math.min(main.y, win.height - height - 8))
                }
            }
            Loader {
                active: menu.wide
                x: menu.toLeft ? main.x - menu.subW - 4 : main.x + main.width + 4
                sourceComponent: Rectangle {
                    id: sp
                    width: 304
                    height: scol.implicitHeight + 24
                    y: Math.max(8, Math.min(main.y, win.height - height - 8))
                    radius: 14
                    color: Theme.gl(Theme.bg, 1)
                    border.width: 1; border.color: Theme.border
                    scale: 0.95 + 0.05 * k; opacity: k
                    transformOrigin: menu.toLeft ? Item.Right : Item.Left
                    property real k: 0
                    Component.onCompleted: k = 1
                    Behavior on k { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
                    Column {
                        id: scol
                        x: 12; y: 12; width: parent.width - 24
                        spacing: 8
                        UiText { text: "Esquema de cores"; color: Theme.muted; font.pixelSize: 12; font.weight: Font.Medium }
                        Flow {
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: ThemeVariants.list.map(v => [v.id, v.label])
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool on: Settings.themeVariant === modelData[0]
                                    width: (scol.width - 12) / 3; height: 32
                                    radius: on ? 16 : 9
                                    color: on ? Theme.accent : (vm.containsMouse ? Theme.cardHi : Theme.track)
                                    Behavior on radius { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    UiText { anchors.centerIn: parent; text: modelData[1]; font.pixelSize: 12; font.weight: parent.on ? Font.Bold : Font.Normal; color: parent.on ? Theme.accentText : Theme.text }
                                    MouseArea { id: vm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Settings.themeVariant = modelData[0] }
                                }
                            }
                        }
                        UiText { text: "Wallpaper"; color: Theme.muted; font.pixelSize: 12; font.weight: Font.Medium }
                        UiSeg { fill: true; value: Settings.wpMode; options: [["fill", "Preencher"], ["centered", "Centralizado"], ["collage", "Mosaico"]]; onPicked: v => Settings.wpMode = v }
                        Flickable {
                            visible: Settings.wpMode === "centered"
                            width: parent.width; height: visible ? 80 : 0
                            contentWidth: shapeRow.width; contentHeight: 80
                            clip: true
                            flickableDirection: Flickable.HorizontalFlick
                            boundsBehavior: Flickable.StopAtBounds
                            WheelHandler { onWheel: e => { const f = parent; f.contentX = Math.max(0, Math.min(f.contentWidth - f.width, f.contentX - e.angleDelta.y)) } }
                            ShapePicker { id: shapeRow; width: Shapes.list.length * 80; value: Settings.wpCenterShape; sides: Settings.wpCenterSides; onPicked: v => Settings.wpCenterShape = v }
                        }
                        UiSlider { visible: Settings.wpMode === "centered"; height: visible ? 50 : 0; label: "Tamanho"; from: 20; to: 95; value: Settings.wpCenterSize; suffix: " %"; onMoved: v => Settings.wpCenterSize = Math.round(v) }
                        UiText { text: "Transição"; color: Theme.muted; font.pixelSize: 12; font.weight: Font.Medium }
                        Flow {
                            width: parent.width
                            spacing: 5
                            Repeater {
                                model: [["none", "Nenhuma"], ["fade", "Fade"], ["slide", "Deslizar"], ["wipe", "Cortina"], ["circle", "Círculo"], ["zoom", "Zoom"], ["dissolve", "Dissolver"], ["pixelate", "Pixelar"], ["ripple", "Ondas"], ["blinds", "Persianas"], ["swirl", "Redemoinho"], ["random", "Aleatória"]]
                                delegate: UiButton {
                                    required property var modelData
                                    text: modelData[1]
                                    checked: Settings.wpTransition === modelData[0]
                                    onClicked: Settings.wpTransition = modelData[0]
                                }
                            }
                        }
                    }
                }
            }
        }

        // barra do modo de edicao: pilula no topo, no centro
        Rectangle {
            id: tbar
            // posicao: a primeira que nao cobre nenhum widget (topo ou base; centro, depois deslocada para os lados);
            // se todas cobrem algo, a que cobre menos area
            property bool low: false
            property real cx: 0.5
            function place() {
                const rects = []
                for (let i = 0; i < view.count; i++) {
                    const it = view.itemAt(i); if (!it || !it.visible) continue
                    const p = it.mapToItem(win.contentItem, 0, 0)
                    rects.push([p.x, p.y, p.x + it.width, p.y + it.height])
                }
                const w = tbar.width, h = tbar.height
                let best = null
                for (const lo of [false, true]) {
                    for (const c of [0.5, 0.36, 0.64, 0.24, 0.76]) {
                        const x0 = win.width * c - w / 2, x1 = x0 + w
                        const y0 = lo ? win.area.y + win.area.height - h : win.area.y, y1 = y0 + h
                        let area = 0
                        for (const r of rects) area += Math.max(0, Math.min(x1, r[2]) - Math.max(x0, r[0])) * Math.max(0, Math.min(y1, r[3]) - Math.max(y0, r[1]))
                        if (!best || area < best.area) best = { area: area, lo: lo, c: c }
                        if (area === 0) break
                    }
                    if (best && best.area === 0) break
                }
                low = best.lo; cx = best.c
            }
            Connections { target: DeskState; function onEditingChanged() { if (DeskState.editing) tbar.place() } function onDraggingChanged() { if (DeskState.dragging === "" && DeskState.editing) tbar.place() } }
            x: Math.max(8, Math.min(win.width - width - 8, win.width * cx - width / 2))
            y: low ? win.area.y + win.area.height - height + (DeskState.editing ? 0 : 16) : win.area.y + (DeskState.editing ? 0 : -16)
            Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            opacity: DeskState.editing ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            width: trow.implicitWidth + 16; height: 50; radius: 25
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96)
            border.width: 1; border.color: Theme.border
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            Row {
                id: trow
                anchors.centerIn: parent
                spacing: 4
                UiButton { icon: "plus"; text: "Adicionar"; kind: "ghost"; checked: DeskState.galleryOpen; onClicked: DeskState.openGallery(-1, -1) }
                UiButton { icon: DeskState.locked ? "lock" : "lockOpen"; text: DeskState.locked ? "Travado" : "Travar"; kind: "ghost"; checked: DeskState.locked
                    onClicked: Settings.desktopLocked = !Settings.desktopLocked }
                UiButton { icon: "undo"; kind: "ghost"; enabled: DeskState.undoN > 0; onClicked: DeskState.undo() }
                UiButton { icon: "redo"; kind: "ghost"; enabled: DeskState.redoN > 0; onClicked: DeskState.redo() }
                Rectangle { width: 1; height: 24; color: Theme.border; anchors.verticalCenter: parent.verticalCenter }
                UiButton { icon: "check"; text: "Concluir"; kind: "accent"; onClicked: { DeskState.editing = false; DeskState.selected = "" } }
            }
        }

        // galeria de widgets (so existe aberta)
        Loader {
            anchors.fill: parent
            active: DeskState.galleryOpen
            sourceComponent: WidgetGallery {}
        }
        FadeLayer { target: win.contentItem }   // troca de tema sem tranco (ThemeFade)
    }
}
