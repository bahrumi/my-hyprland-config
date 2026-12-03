// Icone dentro de um quadrado arredondado tingido (selo de cartao, secao e janela). size = lado; raio e icone seguem o tamanho.
import QtQuick
import qs.config

Rectangle {
    id: b
    property string icon
    property real size: 34
    property color iconColor: Theme.accent
    width: size; height: size
    radius: Math.round(size * 0.3)
    color: Theme.tint(0.16)
    UiIcon { anchors.centerIn: parent; name: b.icon; size: Math.round(b.size * 0.52); color: b.iconColor }
}
