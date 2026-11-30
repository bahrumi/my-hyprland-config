// Indicador de carregamento do Material 3 (o MaterialLoadingIndicator do end4): uma forma que gira devagar e, a cada
// 800 ms, vira a proxima (morph) com um salto de 90 graus e um pulo de tamanho. Tudo para quando invisivel ou parado.
// clicked() so com clickable (ex.: refazer a busca da letra).
import QtQuick
import qs.config

Item {
    id: lb
    property bool running: true
    property real size: 48
    property color color: Theme.primaryContainerInk
    property color bg: Theme.primaryContainer
    property bool showBg: true                     // circulo atras, como no end4
    property bool clickable: false
    property var shapes: ["softburst", "cookie9", "pentagon", "pill", "sunny", "cookie4", "oval"]
    signal clicked()
    implicitWidth: size
    implicitHeight: size

    readonly property bool active: running && visible
    property int step: 0
    Timer {
        interval: 800; repeat: true; running: lb.active
        onTriggered: {
            lb.step = (lb.step + 1) % Math.max(1, lb.shapes.length)
            jump.restart()
            pulse.restart()
        }
    }
    onActiveChanged: if (!active) { jump.stop(); pulse.stop(); flower.scale = 1 }

    Rectangle {
        anchors.fill: parent
        visible: lb.showBg
        radius: width / 2
        color: lb.bg
    }
    Item {
        anchors.centerIn: parent
        width: lb.size * 0.7; height: width
        RotationAnimator on rotation { running: lb.active; from: 0; to: 360; duration: 12000; loops: Animation.Infinite }
        Flower {
            id: flower
            anchors.fill: parent
            shape: lb.shapes[lb.step] ?? "circle"
            color: lb.color
            RotationAnimator {
                id: jump; target: flower
                from: flower.rotation % 360; to: from + 90
                duration: 350; easing.type: Easing.InOutQuad
            }
            SequentialAnimation {
                id: pulse
                ScaleAnimator { target: flower; from: 1; to: 1.2; duration: 180; easing.type: Easing.OutCubic }
                ScaleAnimator { target: flower; from: 1.2; to: 1; duration: 570; easing.type: Easing.OutCubic }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: lb.clickable
        cursorShape: lb.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: lb.clicked()
    }
}
