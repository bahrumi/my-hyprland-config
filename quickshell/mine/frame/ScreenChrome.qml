// Moldura e barras de uma tela extra (a principal e desenhada pelo shell.qml): as mesmas barras do usuario,
// sem notificacoes, indicador nem paineis (esses abrem so na tela principal).
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import qs.bar
import qs.config

Scope {
    id: root
    required property var screenObj
    property var p: ({})   // progresso (0..1) das barras desta tela
    function setP(i: int, v: real): void { const c = Object.assign({}, p); c[i] = v; p = c }
    readonly property var geo: frame.geo

    PanelWindow {
        id: frame
        screen: root.screenObj
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "mine-frame"   // a regra de blur do Hyprland casa com este nome
        readonly property var geo: Geometry.compute(width, height, root.p, true)
        readonly property color fillC: Qt.rgba(Settings.barColor.r, Settings.barColor.g, Settings.barColor.b, Settings.glass ? Settings.glassOpacityEff / 100 : 1)
        FrameSdf {
            id: sdfFrame
            anchors.fill: parent
            visible: Settings.frameSdf && fits
            geo: frame.geo
            fill: frame.fillC
        }
        Shape {
            anchors.fill: parent
            visible: !sdfFrame.visible
            preferredRendererType: Shape.GeometryRenderer
            layer.enabled: visible
            layer.samples: 4   // multisample na GPU em vez da textura em 2x
            ShapePath {
                fillColor: frame.fillC
                strokeColor: "transparent"
                fillRule: ShapePath.WindingFill
                PathSvg { path: frame.geo.path }
            }
        }
    }

    Variants {
        model: Settings.bars.map((b, i) => i)
        delegate: BarWindow {
            screen: root.screenObj
            geo: root.geo
            sink: root
        }
    }

    // reserva de espaco: empurra as janelas dos apps para fora da moldura desta tela
    Repeater {
        model: ["top", "bottom", "left", "right"]
        delegate: PanelWindow {
            id: rs
            required property string modelData
            screen: root.screenObj
            readonly property int zone: Math.round(root.geo.zone[modelData] ?? 0)
            visible: zone > 0
            anchors {
                top: modelData !== "bottom"
                bottom: modelData !== "top"
                left: modelData !== "right"
                right: modelData !== "left"
            }
            implicitWidth: 1
            implicitHeight: 1
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: zone
            color: "transparent"
            mask: Region {}
        }
    }
}
