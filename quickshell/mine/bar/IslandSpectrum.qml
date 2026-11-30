// O Loader da ilha só cria este consumidor enquanto o espectro está à vista.
import QtQuick
import QtQuick.Shapes
import qs.config
import qs.services

Item {
    id: spectrum
    required property bool wave
    required property color ink
    implicitWidth: wave ? 40 : 16
    implicitHeight: 16

    Component.onCompleted: Cava.use()
    Component.onDestruction: Cava.release()
    property real phase: 0
    Timer {
        interval: spectrum.wave ? 70 : 120
        repeat: true
        running: spectrum.visible && !Cava.available
        onTriggered: spectrum.phase = Date.now() / 300
    }

    Loader {
        anchors.fill: parent
        sourceComponent: spectrum.wave ? waveform : bars
    }
    Component {
        id: waveform
        Shape {
            id: line
            // A onda tem 40 px. Agrupa amostras próximas e dorme quando o áudio fica estável.
            property var samples: []
            Component.onCompleted: samples = Cava.values
            Connections {
                target: Cava
                function onValuesChanged() { if (!sampleTimer.running) sampleTimer.start() }
            }
            Timer { id: sampleTimer; interval: 70; onTriggered: line.samples = Cava.values }
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: spectrum.ink; strokeWidth: 1.8; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathPolyline {
                    path: {
                        const points = [], samples = line.samples
                        for (let i = 0; i <= 14; ++i) {
                            const v = samples.length ? samples[Math.floor(i * samples.length / 15)]
                                : Cava.available ? 0 : 0.3 + 0.5 * Math.abs(Math.sin(spectrum.phase + i))
                            points.push(Qt.point(1 + i * (line.width - 2) / 14, line.height / 2 + (i % 2 ? -1 : 1) * v * (line.height / 2 - 2)))
                        }
                        return points
                    }
                }
            }
        }
    }
    Component {
        id: bars
        Row {
            spacing: 2
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    readonly property real level: Cava.values.length ? Cava.values[Math.floor(index * Cava.values.length / 4)]
                        : Cava.available ? 0 : 0.3 + 0.6 * Math.abs(Math.sin(spectrum.phase + index))
                    width: 2.5; height: 3 + 11 * level; radius: 1.25; color: spectrum.ink
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
