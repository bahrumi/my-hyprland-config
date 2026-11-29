// Visuais (presets do shell inteiro): o que cada um guarda e escolhido por grupos (widgets, wallpaper, barras, cores,
// animacoes, paineis, tela de bloqueio, Hyprland, fontes). O que e pessoal nunca entra (cidade do clima, apps fixados,
// tarefas, historico do launcher, inatividade...). Os "layouts prontos" (so widgets) continuam no DeskState.
// Aplicar guarda o visual de antes: Looks.undo() volta. Exportar gera um .zip com o wallpaper e as imagens usadas;
// importar aceita so as chaves conhecidas (scripts/looks.py).
// IPC: qs -c mine ipc call looks apply <nome> | undo | save <nome> | list | export <nome> | scan | import <zip>
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property var groups: [
        { id: "widgets", label: "Widgets", icon: "dashboard", def: true,
          keys: ["desktopWidgets", "desktopOn", "desktopCardStyle", "desktopCard", "desktopShadow", "desktopTone",
                 "desktopBlur", "desktopShadowCards", "desktopShadowMode", "desktopShadowOffset", "desktopShadowSize", "desktopShadowStrength"] },
        { id: "wallpaper", label: "Wallpaper", icon: "wallpaper", def: true,
          keys: ["wallpaper", "wpTransition", "wpDuration", "wpTransMs", "wpEasing", "wpWipeAngle", "wpParallax",
                 "wpMode", "wpBgRole", "wpDim", "wpDimWhen", "wpBlur", "wpBlurSide", "wpBlurSplit", "wpBlurWhen", "wpWsParallax", "wpWsVertical",
                 "wpCenterShape", "wpCenterSides", "wpCenterSize", "wpCenterSpin", "wpCenterLocked",
                 "wpCollage", "wpCollageTree", "wpCollageLayout", "wpCollageGap", "wpCollageMargin", "wpCollageRadius", "wpCollageEntrance"] },
        { id: "bars", label: "Barras e moldura", icon: "bars", def: true,
          keys: ["bars", "edge", "roundness", "roundCustom", "cornerRadius", "fillet", "topRadius", "outline", "frameElastic", "barsPanelMode", "hideDelay", "showDelay"] },
        { id: "colors", label: "Cores e vidro", icon: "palette", def: true,
          keys: ["themeOn", "themeMode", "themeSource", "themePreset", "themePresetPrimary", "themePresetSecondary", "themeVariant", "userAccent", "userBarColor", "userTextColor",
                 "glass", "glassOpacity", "glassRim", "glintLen", "glintFreq", "glintPower", "glintShift", "glintThick", "frameRole", "glassAuto", "glassSplit", "glassContent", "uiOled", "cornerMode", "shellBlur", "shellGrain", "shellIgnoreAlpha",
                 "themeBorders", "themeBorderA", "themeBorderB", "themeBorderIn", "themeBorderAngle", "themeBorderAlpha", "themeBorderInAlpha",
                 "themeGtk", "themeQt", "themeKitty", "themeBrave"] },
        { id: "anims", label: "Animações", icon: "animation", def: true, keys: ["animCfg"] },
        { id: "windows", label: "Janelas (barra de botões, gelatina e lâmpada mágica)", icon: "window", def: true, keys: ["hyprWin"] },
        { id: "panels", label: "Painéis e composição", icon: "frame", def: true,
          keys: ["launcherDocked", "launcherSide", "launcherPos", "launcherOffset", "launcherFillet", "launcherRadius", "launcherWidth", "launcherRows", "launcherIcon",
                 "homeDocked", "homeSide", "homeOffset", "homeFillet", "homeRadius", "homeBanner", "homeBannerImage", "homeColumns", "homeToggleStyle",
                 "wpPickerDocked", "wpPickerSide", "wpPickerOffset", "wpLayout", "wpPickerFillet", "wpPickerRadius", "wpPickerGap", "wpPickerCount", "wpCardRadius",
                 "notifDocked", "notifSide", "notifAnchor", "notifCorner", "notifFillet", "notifRadius", "notifWidth",
                 "osdDocked", "osdSide", "leftDocked"] },
        { id: "profile", label: "Perfil", icon: "account", def: true, keys: ["profileFace", "profileDesc", "profileDescText"] },
        { id: "terminal", label: "Terminal", icon: "console", def: true, keys: ["termLook", "termPrompt", "termFetch"] },
        { id: "lock", label: "Tela de bloqueio", icon: "lock", def: true, keys: ["lockBlur", "lockDim", "lockMedia", "lockSeconds", "lockClock", "lockClockPos", "lockChars", "lockWallpaper"] },
        { id: "hypr", label: "Hyprland (desfoque e sombras)", icon: "blur", def: false,
          keys: ["blurManaged", "blurEnabled", "blurSize", "blurPasses", "blurNoise", "blurContrast", "blurBrightness", "blurVibrancy",
                 "winShadowMode", "winShadowRole", "winShadowColor", "winShadowAlpha", "winShadowOffset", "winShadowFocusOnly"] },
        { id: "fonts", label: "Fontes e cursor", icon: "textBox", def: false, keys: ["fontUi", "fontMono", "fontNumbers", "fontTitle", "fontReading", "fontExpressive", "sysCursor", "sysCursorSize"] }
    ]
    readonly property var allKeys: groups.reduce((a, g) => a.concat(g.keys), [])
    function group(id) { return groups.find(g => g.id === id) ?? null }
    function groupsOf(data) { return groups.filter(g => g.keys.some(k => data && data[k] !== undefined)).map(g => g.id) }
    // presets antigos guardavam as cores calculadas (so leitura)
    readonly property var legacy: ({ accent: "userAccent", barColor: "userBarColor", textColor: "userTextColor" })

    readonly property var list: (Settings.presets || []).map(p => Object.assign({ groups: groupsOf(p.data) }, p))
    property string current: ""
    property var undoData: null
    property string undoName: ""
    property string lastError: ""

    function clone(v) { return v === undefined ? undefined : JSON.parse(JSON.stringify(v)) }
    // raios: com o "Arredondamento" unico, Settings.<raio> virou so leitura (vem da porcentagem) e o valor proprio fica em
    // <raio>Raw. Gravar no de leitura lancava erro e interrompia a aplicacao no meio: contorno, cores, animacoes e a posicao
    // dos paineis ficavam de fora. O visual guarda o proprio e "roundCustom" diz qual vale
    readonly property var roundBase: ({ cornerRadius: 24, fillet: 13, topRadius: 11, homeFillet: 13, homeRadius: 14, notifFillet: 12, notifRadius: 14,
        launcherRadius: 20, launcherFillet: 33, wpPickerRadius: 21, wpPickerFillet: 40, wpCardRadius: 13 })
    function slot(k) { return roundBase[k] !== undefined ? k + "Raw" : k }
    // janelas: as opcoes do Hyprland ficam todas juntas em Settings.hyprCfg (teclado, mouse e sistema tambem). O visual guarda so as
    // das janelas, numa chave propria ("hyprWin"): aparencia, sombra, modo tradicional, barra de botoes, gelatina e lampada magica.
    // A opcao no padrao vai como null, para aplicar o visual voltar exatamente ao que estava ao salvar
    readonly property var winKeys: HyprConf.options.filter(o => ["windows", "shadow", "wobble", "bars"].indexOf(o.group) >= 0 || o.key === "mine:float_all").map(o => o.key)
    function has(k) { return k === "hyprWin" || Settings[slot(k)] !== undefined }
    function read(k) {
        if (k === "hyprWin") {
            const c = Settings.hyprCfg || {}, o = {}
            for (const w of winKeys) o[w] = c[w] === undefined ? null : clone(c[w])
            return o
        }
        return clone(Settings[slot(k)])
    }
    function put(k, v) {
        if (k === "hyprWin") {   // so as chaves das janelas; o resto do hyprCfg fica como esta
            const c = Object.assign({}, Settings.hyprCfg || {})
            for (const w of Object.keys(v || {})) {
                if (winKeys.indexOf(w) < 0) continue
                if (v[w] === null) delete c[w]
                else c[w] = clone(v[w])
            }
            Settings.hyprCfg = c
            return
        }
        try { Settings[slot(k)] = clone(v) } catch (e) { console.warn("visual: " + k + " nao aplicado: " + e) }   // uma chave ruim nao para as outras
    }
    // files: ao salvar de verdade (a previa da pagina inicial tambem tira retratos e nao deve copiar arquivos)
    function snapshot(gids, files, facePath) {
        const d = {}
        for (const g of groups) if (gids.indexOf(g.id) >= 0) for (const k of g.keys) if (has(k)) d[k] = read(k)
        if (files && gids.indexOf("profile") >= 0) d.profileFace = storeFace(facePath)
        return d
    }

    // ---------------- foto de perfil (~/.face) ----------------
    // o visual guarda uma copia (com extensao: assim tambem vai no .zip). Aplicar troca a foto como o editor (set_face.py):
    // a anterior fica em ~/.face.prev e a primeira foto, em ~/.face.orig, nunca e sobrescrita
    readonly property string faceDir: Quickshell.env("HOME") + "/.local/share/quickshell-mine/looks/faces"
    function storeFace(dest) {
        if (!dest || dest.indexOf(faceDir + "/") !== 0) dest = faceDir + "/" + Date.now() + ".jpg"
        faceCopy.exec(["sh", "-c", 'mkdir -p "$1" && [ -f "$2" ] && cp -f "$2" "$3"', "sh", faceDir, Profile.facePath, dest])
        return dest
    }
    function setFace(src, keepUndo) {
        if (!src) return
        faceSet.exec(["sh", "-c", 'f="$HOME/.face"; [ -f "$1" ] || exit 1; mkdir -p "$2"
            if [ -f "$f" ]; then [ -f "$f.orig" ] || cp -p "$f" "$f.orig"; [ "$3" = 1 ] && cp -p "$f" "$2/undo.jpg"; cp -p "$f" "$f.prev"; fi
            cp -f "$1" "$f.tmp" && mv -f "$f.tmp" "$f"', "sh", src, faceDir, keepUndo ? "1" : "0"])
    }
    Process { id: faceCopy }
    Process { id: faceSet; onExited: code => { if (code === 0) Profile.version++ } }
    function uniqueName(base) {
        const taken = n => (Settings.presets || []).some(p => p.name === n) || DeskState.builtins.some(p => p.name === n)
        let n = base, i = 2
        while (taken(n)) n = base + " " + i++
        return n
    }
    function defaultGroups() { return groups.filter(g => g.def).map(g => g.id) }
    function save(name, gids, desc) {
        name = uniqueName((name || "").trim() || "Meu visual")
        const l = clone(Settings.presets || [])
        l.push({ name: name, desc: (desc || "").trim(), created: Date.now(), data: snapshot(gids && gids.length ? gids : defaultGroups(), true) })
        Settings.presets = l
        current = name
        return name
    }
    function overwrite(name) {
        const l = clone(Settings.presets || []), p = l.find(x => x.name === name)
        if (!p) return
        // visuais de antes dos grupos Perfil e Terminal (marcados por padrao) passam a guarda-los ao atualizar
        const gids = groupsOf(p.data)
        if ((p.created || 0) < 1795402800000 && gids.indexOf("lock") >= 0) for (const g of ["profile", "terminal"]) if (gids.indexOf(g) < 0) gids.push(g)
        p.data = snapshot(gids, true, p.data.profileFace); p.created = Date.now()
        Settings.presets = l
    }
    function rename(name, to) {
        to = (to || "").trim()
        if (!to || to === name || list.some(p => p.name === to) || DeskState.builtins.some(p => p.name === to)) return name
        const l = clone(Settings.presets || []), p = l.find(x => x.name === name)
        if (p) p.name = to
        Settings.presets = l
        if (current === name) current = to
        return to
    }
    function remove(name) {
        const p = (Settings.presets || []).find(x => x.name === name)
        Settings.presets = (Settings.presets || []).filter(x => x.name !== name)
        const f = p && p.data ? p.data.profileFace : ""
        if (f && f.indexOf(faceDir + "/") === 0 && !Settings.presets.some(x => x.data && x.data.profileFace === f)) faceCopy.exec(["rm", "-f", f])
    }
    function setGroups(name, gids) {   // tira grupos de um visual salvo (para acrescentar e preciso salvar de novo)
        const l = clone(Settings.presets || []), p = l.find(x => x.name === name)
        if (!p) return
        const keep = {}
        for (const g of groups) if (gids.indexOf(g.id) >= 0) for (const k of g.keys) if (p.data[k] !== undefined) keep[k] = p.data[k]
        p.data = keep
        Settings.presets = l
    }

    // aplica so as chaves conhecidas; guarda o estado de antes para desfazer
    function applyData(d0, label) {
        const d = Settings.cleanDesk(d0 || {})   // visuais salvos antes do corte das opcoes dos widgets
        const keys = Object.keys(d || {}).map(k => legacy[k] ?? k).filter(k => allKeys.indexOf(k) >= 0)
        if (!keys.length) return false
        const before = {}
        for (const k of keys.concat(["roundCustom", "roundness"])) before[k] = k === "profileFace" ? faceDir + "/undo.jpg" : read(k)
        undoData = before; undoName = label
        ThemeFade.settle()   // a fusao das cores espera barras e widgets terminarem de se rearranjar
        // visual de antes do arredondamento unico: raios proprios so se diferem do padrao (senao segue a porcentagem em 100%)
        if (d.roundCustom === undefined && Object.keys(roundBase).some(k => d[k] !== undefined)) {
            const custom = Object.keys(roundBase).some(k => d[k] !== undefined && d[k] !== roundBase[k])
            put("roundCustom", custom)
            if (!custom) put("roundness", 100)
        }
        for (const k0 of Object.keys(d)) {
            const k = legacy[k0] ?? k0
            if (allKeys.indexOf(k) < 0) continue
            if (k === "wallpaper") { if (d[k0] && d[k0] !== Settings.wallpaper) Settings.wallpaper = d[k0]; continue }
            if (k === "profileFace") { setFace(d[k0], true); continue }
            if (!has(k)) continue
            put(k, d[k0])
        }
        return true
    }
    function apply(name) {
        const p = (Settings.presets || []).find(x => x.name === name) ?? DeskState.builtins.find(x => x.name === name)
        if (!p) return false
        applyData(p.data || {}, name)
        current = name
        DeskState.lastApplied = name
        undoT.restart()
        return true
    }
    function undo() {
        if (!undoData) return
        const d = undoData
        undoData = null
        ThemeFade.settle()
        for (const k of Object.keys(d)) {
            if (k === "wallpaper") { if (d[k]) Settings.wallpaper = d[k]; continue }
            if (k === "profileFace") { setFace(d[k], false); continue }
            put(k, d[k])
        }
        current = ""; DeskState.lastApplied = ""
    }
    Timer { id: undoT; interval: 60000; onTriggered: root.undoData = null }   // o desfazer vale por um minuto

    // ---------------- exportar / importar (.zip) ----------------
    readonly property string script: Qt.resolvedUrl("scripts/looks.py").toString().replace("file://", "")
    readonly property string tmpJson: Quickshell.env("HOME") + "/.cache/quickshell-mine/look-export.json"
    property var found: []        // .zip de visuais achados (Downloads, pasta pessoal, pasta de wallpapers)
    property string busy: ""
    signal done(string msg)
    FileView { id: tmpFile; path: root.tmpJson }
    function exportZip(name) {
        const p = (Settings.presets || []).find(x => x.name === name)
        if (!p || busy) return
        tmpFile.setText(JSON.stringify({ app: "quickshell-mine", version: 1, name: p.name, desc: p.desc || "", created: p.created, data: p.data }))
        busy = "export"
        proc.command = ["python3", script, "export", tmpJson]
        proc.running = true
    }
    function scan() { if (busy) return; busy = "scan"; proc.command = ["python3", script, "scan", Xdg.resolve(Settings.wpDir)]; proc.running = true }
    function importZip(path) {
        if (busy) return
        busy = "import"
        proc.command = ["python3", script, "import", path, Xdg.resolve(Settings.wpDir), JSON.stringify(allKeys.concat(Object.keys(legacy)))]
        proc.running = true
    }
    Process {
        id: proc
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: code => {
            const what = root.busy
            root.busy = ""
            if (code !== 0) { root.lastError = err.text.trim().split("\n").pop() || ("erro " + code); root.done("Falhou: " + root.lastError); return }
            let r = {}
            try { r = JSON.parse(out.text) } catch (e) { root.done("Falhou: resposta invalida"); return }
            if (what === "scan") { root.found = r.files || []; return }
            if (what === "export") { root.done("Exportado em " + r.path); Quickshell.execDetached(["notify-send", "-a", "Quickshell", "Visual exportado", r.path]); return }
            if (what === "import") {
                const l = root.clone(Settings.presets || [])
                const name = root.uniqueName(r.name || "Importado")
                l.push({ name: name, created: Date.now(), imported: true, data: r.data })
                Settings.presets = l
                root.done("Importado como “" + name + "”" + (r.missing && r.missing.length ? " (faltaram " + r.missing.length + " arquivo(s))" : ""))
                root.scan()
            }
        }
    }

    IpcHandler {
        target: "looks"
        function apply(name: string): bool { return root.apply(name) }
        function undo(): void { root.undo() }
        function save(name: string): string { return root.save(name, root.defaultGroups()) }
        function list(): string { return JSON.stringify(root.list.map(p => ({ name: p.name, groups: p.groups }))) }
        function exportZip(name: string): void { root.exportZip(name) }
        function scan(): string { root.scan(); return JSON.stringify(root.found) }
        function importZip(path: string): void { root.importZip(path) }
        function remove(name: string): void { root.remove(name) }
    }
}
