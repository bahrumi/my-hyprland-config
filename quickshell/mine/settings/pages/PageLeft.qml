// Pagina "Painel lateral" (kit Set*): a barra lateral esquerda (IA e tradutor). Veio de Paineis > Tela e cantos.
import QtQuick
import qs.config
import qs.settings
import qs.ui

SetPage {
    id: page
    title: "Painel lateral"
    subtitle: "A barra lateral esquerda, com a IA e o tradutor"

    SetSection {
        title: "Barra lateral esquerda"; icon: "dock"
        SetRow { icon: "frame"; label: "Acoplada à moldura"; description: "Sai da borda como uma barra; desligado, flutua. Abre por um canto ativo ou pela ação Barra lateral esquerda"; checked: Settings.leftDocked; onToggled: on => Settings.leftDocked = on }
    }
}
