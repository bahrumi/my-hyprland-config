// Indice compartilhado pelas Configuracoes e pelo launcher. As paginas de sondagem ficam fora da janela.
import QtQuick

Item {
    id: catalog
    required property var sources
    property var entries: []
    property bool building: false
    visible: false
    width: 760; height: 10

    function norm(text) {
        return String(text ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    }
    function matches(query, limit) {
        const q = norm(query).trim()
        if (!q) return []
        const words = q.split(/\s+/)
        const ranked = []
        for (const entry of entries) {
            if (!words.every(word => entry.terms.includes(word))) continue
            const rank = entry.name === q ? 120 : entry.name.startsWith(q) ? 100 : entry.name.includes(q) ? 60 : 20
            ranked.push({ entry, score: rank + (entry.label ? 0 : 5) })
        }
        return ranked.sort((a, b) => b.score - a.score).slice(0, limit).map(hit => hit.entry)
    }
    function collect(page, source, out, keys) {
        const visited = new Set()
        function add(card, label, desc) {
            const key = JSON.stringify([source.pg.id, source.sub, card, label])
            if (keys.has(key)) return
            keys.add(key)
            const pageLabel = source.pg.label
            out.push({ page: source.pg.id, sub: source.sub, pageLabel, card, label, desc,
                name: norm(label || card), terms: norm([label, card, desc, pageLabel].join(" ")) })
        }
        function visit(item, card) {
            if (!item || visited.has(item)) return
            visited.add(item)
            if (typeof item.title === "string" && item.title && item.subtitle !== undefined) {
                card = item.title
                add(card, "", item.subtitle ?? "")
            } else if (card && typeof item.label === "string" && item.label.length > 1
                    && (item.setRow === true || item.checked !== undefined || item.from !== undefined)) {
                add(card, item.label, item.description ?? "")
            }
            if (item.item) visit(item.item, card)
            for (const child of item.children ?? []) visit(child, card)
        }
        visit(page, "")
    }
    function build() {
        if (building || entries.length) return
        building = true
        const pending = sources.slice(), out = [], keys = new Set()
        function next() {
            const source = pending.shift()
            if (!source) { catalog.entries = out; catalog.building = false; return }
            const job = source.comp.incubateObject(catalog, { width: catalog.width }, Qt.Asynchronous)
            function finish() {
                if (job.object) {
                    catalog.collect(job.object, source, out, keys)
                    job.object.destroy()
                }
                Qt.callLater(next)
            }
            if (job.status === Component.Loading)
                job.onStatusChanged = status => { if (status !== Component.Loading) finish() }
            else finish()
        }
        next()
    }
}
