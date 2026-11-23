// Desenho dos icones do app Arquivos nos tres estilos proprios: "layers" (camadas com degrade, papel e fio de luz),
// "flat" (duas cores chapadas, como as pastas do macOS desde o Big Sur) e "line" (traco fino de uma cor, como SF Symbols
// e Lucide). Fonte unica: o app (Art.qml) e o shell (AppThemes.qml, icone da dock) importam este arquivo.
// Cores entram e saem como "#rrggbb"; grade de 48 com os cantos de 4 do shell. small = tamanho de lista (< 28 px).
.pragma library

function rgb(h) { const s = h.replace("#", "").slice(-6); return [0, 2, 4].map(i => parseInt(s.substr(i, 2), 16) / 255) }
function hex(c) { return "#" + c.map(x => Math.round(Math.max(0, Math.min(1, x)) * 255).toString(16).padStart(2, "0")).join("") }
function mix(a, b, t) { const x = rgb(a), y = rgb(b); return hex(x.map((v, i) => v + (y[i] - v) * t)) }

const FOLDER = "M5 13a4 4 0 0 1 4-4h9.2a3 3 0 0 1 2.1.9l2.4 2.4a3 3 0 0 0 2.1.9H39a4 4 0 0 1 4 4v19a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z"
const FRONT = "M5 21a4 4 0 0 1 4-4h30a4 4 0 0 1 4 4v15a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z"
const SHEET = "M13 4h14.6a3 3 0 0 1 2.1.9l8.4 8.4a3 3 0 0 1 .9 2.1V40a4 4 0 0 1-4 4H13a4 4 0 0 1-4-4V8a4 4 0 0 1 4-4z"
const FOLD = "M28 4.4V12a3 3 0 0 0 3 3h7.6z"

// px = tamanho em pixels de tela: o Qt ignora o sourceSize de SVG vindo de data: URL e rasteriza no tamanho do proprio SVG
// (sem width/height = o viewBox, 48), ampliando depois: a 96 px a borda virava uma rampa de 2 px (borrado)
function wrap(body, vb, px) {
    const sz = px > 0 ? ' width="' + px + '" height="' + px + '"' : ""
    return '<svg xmlns="http://www.w3.org/2000/svg"' + sz + ' viewBox="' + (vb || "0 0 48 48") + '">' + body + "</svg>"
}

// corpo da pasta (sem o <svg>), na cor f
function folderBody(style, f, light, small) {
    const k = "#000000", w = "#ffffff"
    if (style === "flat")
        return '<path d="' + FOLDER + '" fill="' + mix(f, k, light ? 0.14 : 0.2) + '"/><path d="' + FRONT + '" fill="' + f + '"/>'
    if (style === "line") {
        const sw = small ? 3.6 : 2.4
        return '<path d="' + FOLDER + '" fill="' + f + '" fill-opacity="0.13" stroke="' + f + '" stroke-width="' + sw + '" stroke-linejoin="round"/>'
            + '<path d="M5 21h38" stroke="' + f + '" stroke-width="' + sw + '" stroke-linecap="round" fill="none"/>'
    }
    // camadas: as duas no mesmo matiz (a de tras so mais escura), uma folha de papel entre elas, a sombra da frente sobre o
    // papel e um fio de luz na borda de cima (a luz de cima do vidro do shell)
    const paper = light ? mix(w, f, 0.05) : mix("#f0f0f5", f, 0.08)
    return '<defs><linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + mix(f, k, 0.18) + '"/><stop offset="1" stop-color="' + mix(f, k, 0.3) + '"/></linearGradient>'
        + '<linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + mix(f, w, 0.4) + '"/><stop offset="0.06" stop-color="' + mix(f, w, 0.12) + '"/><stop offset="1" stop-color="' + mix(f, k, 0.06) + '"/></linearGradient>'
        + '<linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.2"/></linearGradient></defs>'
        + '<path d="' + FOLDER + '" fill="url(#b)"/>'
        + '<rect x="8.5" y="13.8" width="31" height="10" rx="1.8" fill="' + paper + '"/>'
        + '<rect x="6" y="14.8" width="36" height="2.4" fill="url(#s)"/>'
        + '<path d="' + FRONT + '" fill="url(#f)"/>'
}
function folder(style, f, light, small, px) { return wrap(folderBody(style, f, light, small), "", px) }

// folha: page/fold = superficie, line = cor do traco (estilo contorno)
function sheet(style, page, fold, line, small, px) {
    if (style === "line") {
        const sw = small ? 3.4 : 2.2
        return wrap('<path d="' + SHEET + '" fill="' + line + '" fill-opacity="0.06" stroke="' + line + '" stroke-width="' + sw + '" stroke-linejoin="round"/>'
            + '<path d="M28 4.6V12a3 3 0 0 0 3 3h7.4" fill="none" stroke="' + line + '" stroke-width="' + sw + '" stroke-linejoin="round"/>', "", px)
    }
    return wrap('<path d="' + SHEET + '" fill="' + page + '"/><path d="' + FOLD + '" fill="' + fold + '"/>', "", px)
}

// icone do app (dock e launcher): a pasta do estilo, recortada para ocupar o quadro; no contorno, traco mais grosso e
// preenchimento mais forte para ficar cheio a ~32 px ao lado de icones coloridos
function appIcon(style, f, light) {
    if (style === "line")
        return wrap('<path d="' + FOLDER + '" fill="' + f + '" fill-opacity="0.24" stroke="' + f + '" stroke-width="3.2" stroke-linejoin="round"/>'
            + '<path d="M5 21h38" stroke="' + f + '" stroke-width="3.2" stroke-linecap="round" fill="none"/>', "2 3 44 44")
    return wrap(folderBody(style, f, light, false), "3 4 42 42")
}
