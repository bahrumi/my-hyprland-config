// SetPage: pagina das configuracoes feita com o kit (substitui o cabecalho da janela).
// Titulo grande + uma linha de descricao opcional (a janela os desenha e os encolhe numa barra ao rolar), depois a previa ao vivo (preview: um SetPreview ou qualquer Item)
// e as secoes (SetSection) como filhos. A janela centraliza a pagina com largura maxima SetK.maxWidth.
// Exemplo:
//   SetPage {
//       title: "Tema e cores"; subtitle: "Cores, transparência e fontes"
//       preview: SetPreview { ... }
//       SetSection { title: "Modo"; icon: "themeAuto"; SetRow { ... } }
//   }
import QtQuick
import qs.config
import qs.ui

Column {
    id: page
    readonly property bool kitPage: true      // a janela esconde o cabecalho antigo para estas paginas
    readonly property int maxWidth: SetK.maxWidth
    // O catálogo cria uma cópia só para ler os rótulos. Serviços pertencem à página aberta.
    readonly property bool indexOnly: parent instanceof SettingsIndex
    property string title
    property string subtitle
    property alias preview: prevBox.data
    default property alias sections: body.data
    // atalhos "Nesta pagina" (a janela desenha; aqui so se guarda o lugar deles, sob o titulo)
    property bool hasNav: true   // comeca reservado (as pilulas chegam um instante depois e empurravam a pagina)
    // O titulo grande e a barra compacta sao desenhados pela janela (SettingsWindow), fixos acima da rolagem, a partir de
    // pageFlick.contentY. Aqui so se reserva o lugar do titulo grande (headH) e o das pilulas.
    readonly property int headH: subtitle !== "" ? 76 : 56
    readonly property real navY: head.height - SetK.lg - 32

    width: parent ? parent.width : SetK.maxWidth
    spacing: 0

    Item {
        id: head
        width: parent.width
        height: page.headH + SetK.lg + (page.hasNav ? 32 + SetK.md : 0)
    }
    Column {
        id: prevBox
        z: 5   // popovers da previa passam por cima das secoes
        visible: children.length > 0
        width: parent.width
        bottomPadding: visible ? SetK.xl : 0
    }
    Column {
        id: body
        width: parent.width
        spacing: SetK.xxl
        bottomPadding: SetK.xl
    }
}
