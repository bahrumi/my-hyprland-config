// Pagina "Monitores" (kit Set*): disposicao das telas (previa em escala; clique escolhe a tela), resolucao, taxa, escala,
// giro e posicao de cada monitor (lidos do hyprctl), com a pergunta "ficou bom?" de 15 s (logica em Displays.qml; veio de Janelas,
// mesmas chaves + Settings.hyprMonitors por monitor), brilho (brightnessctl ou ddcutil), luz noturna, protecao contra clarao e taxa variavel (VRR).
// Nada roda com a pagina fechada. Modo de teste (SysAct.dry): mudancas de monitor, VRR e brilho so sao logados.
import Quickshell
import Quickshell.Io
import QtQuick
import qs.config
import qs.services
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Monitores"
    subtitle: "Resolução, escala, posição, brilho e luz noturna das telas"
    readonly property bool live: !indexOnly && visible && Settings.settingsOpen
    property bool acquired: false
    function leave() {
        if (!acquired) return
        acquired = false
        Displays.release()
        if (Displays.secsLeft > 0) Displays.revert()
    }
    onLiveChanged: {
        if (live && !acquired) { acquired = true; SysAct.check(); Displays.use(); HyprConf.refresh(); Brightness.refresh(); ddcProbe.running = true }
        else if (!live) leave()
    }
    Component.onDestruction: leave()

    // horario da luz noturna: 0-23 h e 0-59 min; "7:05" vira "07:05"
    function timeOk(t) { const m = /^(\d{1,2}):(\d{2})$/.exec(t.trim()); return !!m && +m[1] < 24 && +m[2] < 60 }
    function padTime(t) { return t.trim().replace(/^(\d):/, "0$1:") }
    readonly property var mons: Displays.mons
    property string selName: ""
    readonly property var sel: mons.find(m => m.name === selName) ?? mons.find(m => m.focused) ?? mons[0] ?? null
    readonly property var others: sel ? mons.filter(m => m.name !== sel.name) : []

    // resolucoes e taxas a partir de availableModes ("1920x1080@60.00Hz")
    function parseMode(m) { const r = /^(\d+x\d+)@([\d.]+)Hz$/.exec(m); return r ? { res: r[1], hz: parseFloat(r[2]), raw: m } : null }
    readonly property var parsed: sel ? sel.modes.map(parseMode).filter(x => x) : []
    readonly property string curRes: sel ? sel.w + "x" + sel.h : ""
    readonly property real curHz: sel ? parseFloat(sel.mode.split("@")[1]) : 0
    readonly property var resList: { const seen = {}, out = []; for (const m of parsed) if (!seen[m.res]) { seen[m.res] = 1; out.push(m.res) } return out.slice(0, 14) }
    // uma taxa por valor arredondado (a lista do Hyprland repete 59.94 / 60.00)
    readonly property var hzList: { const seen = {}, out = []; for (const m of parsed) if (m.res === curRes) { const k = Math.round(m.hz); if (!seen[k]) { seen[k] = 1; out.push({ hz: k, raw: m.raw }) } } return out }
    function pickRes(res) {
        if (!sel || res === curRes) return
        const c = parsed.filter(m => m.res === res)
        const same = c.find(m => Math.round(m.hz) === Math.round(curHz))
        const best = same ?? c.reduce((a, b) => (b.hz > a.hz ? b : a), c[0])
        Displays.apply(sel.name, { mode: best.raw })
    }
    readonly property var scaleOpts: {
        const o = [1, 1.25, 1.5, 1.75, 2]
        if (sel && o.indexOf(sel.scale) < 0) { o.push(Math.round(sel.scale * 100) / 100); o.sort((a, b) => a - b) }
        return o.map(v => [v, Math.round(v * 100) + " %"])
    }

    // ---- previa: retangulos em escala (logicos), clique escolhe ----
    preview: SetPreview {
        height: 190
        Item {
            id: stage
            anchors.fill: parent
            readonly property real pad: 18
            readonly property real minX: page.mons.reduce((a, m) => Math.min(a, m.x), 1e9)
            readonly property real minY: page.mons.reduce((a, m) => Math.min(a, m.y), 1e9)
            readonly property real bw: Math.max(1, page.mons.reduce((a, m) => Math.max(a, m.x + m.lw), -1e9) - minX)
            readonly property real bh: Math.max(1, page.mons.reduce((a, m) => Math.max(a, m.y + m.lh), -1e9) - minY)
            readonly property real k: Math.min((width - pad * 2) / bw, (height - pad * 2) / bh)
            readonly property real ox: (width - bw * k) / 2
            readonly property real oy: (height - bh * k) / 2
            Repeater {
                model: page.mons
                delegate: Rectangle {
                    id: mr
                    required property var modelData
                    readonly property bool cur: page.sel && page.sel.name === modelData.name
                    x: stage.ox + (modelData.x - stage.minX) * stage.k
                    y: stage.oy + (modelData.y - stage.minY) * stage.k
                    width: Math.max(40, modelData.lw * stage.k) - 3; height: Math.max(28, modelData.lh * stage.k) - 3
                    radius: 8
                    color: cur ? Theme.tint(0.2) : Theme.card
                    border.width: cur ? 2 : 1; border.color: cur ? Theme.accent : Theme.border
                    opacity: modelData.disabled ? 0.45 : 1
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.selName = mr.modelData.name }
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        spacing: 1
                        UiText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: mr.modelData.name; color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                        UiText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: mr.modelData.w + "×" + mr.modelData.h + " · " + (isFinite(parseFloat(mr.modelData.mode.split("@")[1])) ? Math.round(parseFloat(mr.modelData.mode.split("@")[1])) : "—") + " Hz"; color: Theme.muted; font.pixelSize: 11; font.features: { "tnum": 1 } }
                    }
                }
            }
            UiText { visible: page.mons.length === 0; anchors.centerIn: parent; text: Displays.listErr ? "Não consegui ler os monitores" : "Lendo os monitores…"; color: Theme.muted; font.pixelSize: 13 }
        }
    }

    // ---- pergunta de 15 s ----
    SetSection {
        visible: Displays.secsLeft > 0
        title: ""
        SetRow {
            icon: "timer"; label: "Ficou bom? Volta em " + Displays.secsLeft + " s"; description: SysAct.dry ? "Modo de teste: nada foi mudado de verdade" : "Se a tela ficar estranha, ela volta sozinha"
            UiButton { icon: "check"; text: "Manter ajuste"; kind: "accent"; onClicked: Displays.keep() }
            UiButton { icon: "restore"; text: "Voltar ao anterior"; kind: "ghost"; onClicked: Displays.revert() }
        }
    }

    SetSection {
        visible: Displays.revertErr || (Displays.listErr && page.mons.length === 0)
        title: ""
        SetRow {
            icon: "info"
            label: Displays.revertErr ? "Não deu para voltar o ajuste" : "Não consegui ler os monitores"
            description: Displays.revertErr ? "O Hyprland recusou o comando; mude a resolução ou a escala de novo" : "O hyprctl não respondeu; confira se o Hyprland está rodando"
            UiButton { icon: "refresh"; text: "Tentar de novo"; kind: "ghost"; onClicked: { Displays.revertErr = false; Displays.refresh() } }
        }
    }

    // ---- a tela escolhida ----
    SetSection {
        title: "Tela"; icon: "monitor"
        subtitle: page.sel ? page.sel.name + (page.sel.desc !== "" ? " · " + page.sel.desc : "") + " · " + page.sel.w + "×" + page.sel.h + " · escala " + Math.round(page.sel.scale * 100) + " %" : "Nenhum monitor encontrado"
        SetRow { visible: SysAct.dry; icon: "info"; label: "Modo de teste"; description: "Nenhuma mudança é gravada nem aplicada; só aparece no log" }
        SetBlock {
            visible: !!page.sel
            UiText { text: "Resolução"; color: Theme.text; font.pixelSize: SetK.fRow; font.weight: Font.Medium }
            Flow {
                width: parent.width; spacing: SetK.sm
                Repeater {
                    model: page.resList
                    delegate: UiButton { required property string modelData; text: modelData.replace("x", " × "); kind: modelData === page.curRes ? "accent" : "ghost"; onClicked: page.pickRes(modelData) }
                }
            }
            UiText { text: "Taxa de atualização"; color: Theme.text; font.pixelSize: SetK.fRow; font.weight: Font.Medium; topPadding: SetK.xs }
            Flow {
                width: parent.width; spacing: SetK.sm
                Repeater {
                    model: page.hzList
                    delegate: UiButton { required property var modelData; text: modelData.hz + " Hz"; kind: modelData.hz === Math.round(page.curHz) ? "accent" : "ghost"; onClicked: Displays.apply(page.sel.name, { mode: modelData.raw }) }
                }
            }
        }
        SetChoice {
            visible: !!page.sel
            icon: "resize"; label: "Escala"
            options: page.scaleOpts
            value: page.sel ? Math.round(page.sel.scale * 100) / 100 : 1
            onPicked: v => Displays.apply(page.sel.name, { scale: v })
        }
        SetChoice {
            visible: !!page.sel
            icon: "rotate"; label: "Orientação"
            options: [[0, "Normal"], [1, "90°"], [2, "180°"], [3, "270°"]]
            value: page.sel ? page.sel.transform : 0
            onPicked: v => Displays.apply(page.sel.name, { transform: v })
        }
    }

    // ---- posicao (so com mais de uma tela) ----
    SetSection {
        visible: page.others.length > 0
        title: "Posição"; icon: "view_grid"
        subtitle: page.sel ? page.sel.name + " está em " + page.sel.x + ", " + page.sel.y : ""
        Repeater {
            model: page.others
            delegate: SetRow {
                id: pr
                required property var modelData
                icon: "monitor"; label: "Posição em relação a " + modelData.name; description: "Coloque esta tela ao lado dela"
                function put(x, y) { Displays.apply(page.sel.name, { x: Math.round(x), y: Math.round(y) }) }
                UiButton { text: "Esquerda"; kind: "ghost"; onClicked: pr.put(pr.modelData.x - page.sel.lw, pr.modelData.y) }
                UiButton { text: "Direita"; kind: "ghost"; onClicked: pr.put(pr.modelData.x + pr.modelData.lw, pr.modelData.y) }
                UiButton { text: "Acima"; kind: "ghost"; onClicked: pr.put(pr.modelData.x, pr.modelData.y - page.sel.lh) }
                UiButton { text: "Abaixo"; kind: "ghost"; onClicked: pr.put(pr.modelData.x, pr.modelData.y + pr.modelData.lh) }
            }
        }
    }

    // ---- brilho (brightnessctl na tela interna, ou ddcutil nas externas) ----
    property bool ddc: false
    property real ddcValue: 50
    Process { id: ddcProbe; command: ["sh", "-c", "command -v ddcutil >/dev/null && ddcutil getvcp 10 --terse 2>/dev/null | head -1"]
        stdout: StdioCollector { onStreamFinished: { const f = text.trim().split(/\s+/); if (f[0] === "VCP" && f.length >= 5) { page.ddc = true; page.ddcValue = parseInt(f[3]) / Math.max(1, parseInt(f[4])) * 100 } } } }
    Timer { id: ddcT; interval: 450; onTriggered: if (SysAct.real("brilho ddcutil " + Math.round(page.ddcValue))) Quickshell.execDetached(["ddcutil", "setvcp", "10", String(Math.round(page.ddcValue))]) }
    SetSection {
        title: "Brilho"; icon: "sun"
        subtitle: Brightness.available ? "Tela interna (brightnessctl)" : page.ddc ? "Monitor externo (ddcutil)" : "Sem controle de brilho"
        SetSlider {
            visible: Brightness.available
            icon: "sun"; label: "Brilho da tela"; from: 1; to: 100; unit: " %"
            value: Math.round(Brightness.value * 100)
            onMoved: v => { if (SysAct.real("brilho " + v)) Brightness.set(v / 100) }
        }
        SetSlider {
            visible: !Brightness.available && page.ddc
            icon: "sun"; label: "Brilho do monitor"; from: 0; to: 100; unit: " %"
            value: Math.round(page.ddcValue)
            onMoved: v => { page.ddcValue = v; ddcT.restart() }
        }
        SetRow {
            visible: !Brightness.available && !page.ddc
            icon: "info"; label: "Sem controle de brilho"; description: "Monitores externos precisam do ddcutil (e do módulo i2c-dev); telas de notebook, do brightnessctl"
        }
    }

    // ---- luz noturna e protecao contra clarao (vieram de Paineis > Tela e cantos; mesmas chaves) ----
    SetSection {
        title: "Luz noturna"; icon: "night"
        subtitle: !NightLight.available ? "Indisponível" : (NightLight.active ? "Ligada agora (" + Settings.nightTemp + " K)" : "Desligada agora")
        SetRow { visible: !NightLight.available; icon: "info"; label: "Falta o programa da luz noturna"; description: "O hyprsunset não está instalado."
            below: DetailsLine { cmd: "sudo pacman -S hyprsunset" } }
        SetRow {
            enabled: NightLight.available
            icon: NightLight.active ? "sun" : "night"; label: NightLight.active ? "Desligar agora" : "Ligar agora"; description: "Também pelo clique direito no botão Luz noturna do painel"
            UiButton { text: NightLight.active ? "Desligar" : "Ligar"; kind: NightLight.active ? "ghost" : "accent"; onClicked: NightLight.toggle() }
        }
        SetSlider { enabled: NightLight.available; icon: "thermo"; label: "Temperatura"; description: "Menor = mais quente"; from: 1200; to: 6500; step: 100; unit: " K"; def: 4500; value: Settings.nightTemp; onMoved: v => Settings.nightTemp = Math.round(v / 100) * 100 }
        SetSlider { enabled: NightLight.available; icon: "sun"; label: "Brilho"; description: "Reduz o brilho da imagem junto com a cor"; from: 25; to: 100; unit: " %"; def: 100; value: Settings.nightGamma; onMoved: v => NightLight.setGamma(Math.round(v)) }
        SetRow { enabled: NightLight.available; icon: "timer"; label: "Ligar sozinha no horário"; checked: Settings.nightAuto; onToggled: on => Settings.nightAuto = on }
        SetRow {
            visible: Settings.nightAuto; enabled: NightLight.available
            sub: true; label: "Horário"; description: "De uma hora a outra, no formato 19:00"
            UiField { width: 70; text: Settings.nightFrom; horizontalAlignment: Text.AlignHCenter; onEditingFinished: { if (page.timeOk(text)) Settings.nightFrom = page.padTime(text); text = Qt.binding(() => Settings.nightFrom) } }
            UiText { text: "às"; color: Theme.muted; font.pixelSize: 13 }
            UiField { width: 70; text: Settings.nightTo; horizontalAlignment: Text.AlignHCenter; onEditingFinished: { if (page.timeOk(text)) Settings.nightTo = page.padTime(text); text = Qt.binding(() => Settings.nightTo) } }
        }
    }

    SetSection {
        title: "Proteção contra clarão"; icon: "sun"
        SetRow { icon: "sun"; label: "Escurecer clarões"; description: "Escurece a tela quando um site branco aparece de repente; usa mais a placa de vídeo"; checked: Settings.antiFlash; onToggled: on => Settings.antiFlash = on }
        SetSlider { visible: Settings.antiFlash; icon: "gauge"; label: "Intensidade"; description: "Quanto a tela escurece"; from: 0; to: 100; unit: " %"; def: 50; value: Settings.antiFlashStrength; onMoved: v => Settings.antiFlashStrength = Math.round(v) }
    }

    // ---- taxa variavel ----
    SetSection {
        title: "Taxa variável"; icon: "monitor"
        subtitle: "VRR / FreeSync: a tela segue a taxa do jogo (precisa de monitor compatível)"
        SetChoice {
            icon: "monitor"; label: "Quando usar"
            options: [[0, "Desligada"], [1, "Sempre"], [2, "Só em tela cheia"]]
            value: HyprConf.value("misc:vrr") ?? 0
            onPicked: v => { if (SysAct.real("vrr " + v)) HyprConf.set("misc:vrr", v) }
        }
    }

    // ---- avancado: um so bloco, no fim; cada grupo veio da secao de mesmo nome ----
    SetSection {
        title: "Avançado"; icon: "tune"
        subtitle: "Posição exata da tela"
        SetExpander {
            icon: "tune"; label: "Mais ajustes"; description: "Posição exata da tela, em pixels"
            SetGroup { label: "Posição"
                SetRow {
                    sub: true; label: "Posição exata"; description: "Em pixels, a partir do canto da primeira tela"
                    UiField { id: px; width: 70; horizontalAlignment: Text.AlignHCenter; placeholderText: "x"; text: page.sel ? String(page.sel.x) : ""; validator: IntValidator {} }
                    UiField { id: py; width: 70; horizontalAlignment: Text.AlignHCenter; placeholderText: "y"; text: page.sel ? String(page.sel.y) : ""; validator: IntValidator {} }
                    UiButton { text: "Aplicar posição"; kind: "accent"; enabled: !!page.sel; onClicked: { if (page.sel) Displays.apply(page.sel.name, { x: parseInt(px.text) || 0, y: parseInt(py.text) || 0 }) } }
                }
            }
        }
    }
}
