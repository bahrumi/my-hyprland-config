// SetGroup: grupo com subtitulo dentro de um SetExpander (ou SetSection): junta sub-linhas de varias origens sob um nome
// (ex.: "Mouse" e "Teclado" no Avançado da pagina). Os filhos sao as linhas; visible/enabled do grupo valem para todas.
// Leva a mesma divisoria fina das linhas quando nao e o primeiro item.
import QtQuick
import qs.config
import qs.ui

Column {
    id: g
    property string label
    // como o do SetExpander: criado so quando o grupo aparece (expansor aberto), depois das linhas
    property Component lazy: null
    default property alias rows: rowsCol.data
    width: parent ? parent.width : 400
    Item {
        width: parent.width
        height: 44
        Rectangle { visible: g.y > 0; x: SetK.pad; width: parent.width - SetK.pad * 2; height: 1; color: Theme.border; opacity: SetK.dividerA }
        UiText {
            x: SetK.textX
            anchors { bottom: parent.bottom; bottomMargin: SetK.sm }
            width: parent.width - x - SetK.pad
            elide: Text.ElideRight
            text: g.label
            color: Theme.muted
            font.pixelSize: SetK.fSection
            font.weight: Font.DemiBold
            font.letterSpacing: 0.2
        }
    }
    Column { id: rowsCol; width: parent.width }
    Loader { width: parent.width; active: g.lazy !== null && g.visible; visible: active; sourceComponent: g.lazy }
}
