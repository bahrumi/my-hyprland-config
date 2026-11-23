// Formatacao (pt-BR): tamanhos em base 1000 com virgula (como o Nautilus) e datas relativas curtas.
.pragma library

function size(b) {
    if (b === undefined || b === null || b < 0) return ""
    if (b < 1000) return b + (b === 1 ? " byte" : " bytes")
    const u = ["kB", "MB", "GB", "TB"]
    let v = b / 1000, i = 0
    while (v >= 1000 && i < u.length - 1) { v /= 1000; i++ }
    return (v < 10 ? v.toFixed(1) : Math.round(v).toString()).replace(".", ",") + " " + u[i]
}
const months = ["jan.", "fev.", "mar.", "abr.", "mai.", "jun.", "jul.", "ago.", "set.", "out.", "nov.", "dez."]
function pad(n) { return n < 10 ? "0" + n : "" + n }
function date(d) {
    if (d === undefined || d === null || d === 0) return ""
    const t = d instanceof Date ? d : new Date(d)
    if (isNaN(t.getTime())) return ""
    const now = new Date(), hm = pad(t.getHours()) + ":" + pad(t.getMinutes())
    const day = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    if (t.getTime() >= day) return "Hoje, " + hm
    if (t.getTime() >= day - 86400000) return "Ontem, " + hm
    return t.getDate() + " " + months[t.getMonth()] + (t.getFullYear() !== now.getFullYear() ? " " + t.getFullYear() : "") + ", " + hm
}
function full(d) {
    if (!d) return ""
    const t = d instanceof Date ? d : new Date(d)
    return pad(t.getDate()) + "/" + pad(t.getMonth() + 1) + "/" + t.getFullYear() + " " + pad(t.getHours()) + ":" + pad(t.getMinutes())
}
function ms(d) { if (!d) return 0; return d instanceof Date ? d.getTime() : d }
