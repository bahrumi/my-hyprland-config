// Ajudas das pecas dos widgets (DwParts.qml): texto legivel em cima de uma cor e papel de cor -> papel do texto.
.pragma library

function inkOn(c) { return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.56 ? "#15131a" : "#f6f3fa" }
function inkRole(r) {
    return ({ primary: "onPrimary", secondary: "onSecondary", tertiary: "onTertiary", primaryContainer: "onPrimaryContainer",
              secondaryContainer: "onSecondaryContainer", tertiaryContainer: "onTertiaryContainer", error: "onError" })[r] || "text"
}

// saudacao pela hora (Relogio e Usuario)
function greet(h) { return h < 5 ? "Boa noite" : h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite" }

// linhas em cartoes coloridos (Notas e Tarefas): papel da cor da linha i pela opcao rowPalette (cycle = a ordem do ciclo),
// e a cor do fundo/do texto dela (c = a cor do papel, ja resolvida pelo Theme; "none" = sem cor: um veu do texto)
function rowRole(palette, i, cycle) {
    return palette === "primary" ? "primaryContainer" : palette === "tertiary" ? "tertiaryContainer" : palette === "none" ? "none" : cycle[i % cycle.length]
}
function rowFill(role, c, fg) { return role === "none" ? Qt.rgba(fg.r, fg.g, fg.b, 0.08) : c }
function rowInk(role, c, fg) { return role === "none" ? fg : c }
