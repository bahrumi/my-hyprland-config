import QtQuick
import Quickshell
import Quickshell.Wayland
ShellRoot {
    id: rootS
    readonly property var cfg: JSON.parse(Quickshell.env("TB_CFG"))
    PanelWindow {
        id: w
        anchors { top: true; left: true }
        implicitWidth: 1; implicitHeight: 1
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "mine-testbench"
        property int frame: 0
        property int si: 0
        Item {
            id: stage; width: 480; height: 270
            Image { id: a; source: "file://" + rootS.cfg.a; width: 480; height: 270 }
            Image { id: b; source: "file://" + rootS.cfg.b; width: 480; height: 270 }
            ShaderEffectSource { id: ta; sourceItem: a; hideSource: true }
            ShaderEffectSource { id: tbx; sourceItem: b; hideSource: true }
            ShaderEffect {
                id: fx; anchors.fill: parent
                property var src1: ta; property var src2: tbx
                property real progress: rootS.cfg.steps[w.frame]
                property real aspect: width / height
                property real seed: 3.3
                property color glow: Qt.rgba(0.5, 0.8, 0.9, 0.9)
                fragmentShader: "file://" + rootS.cfg.shaders[w.si] + ".qsb"
            }
        }
        Timer {
            interval: 60; repeat: true
            running: a.status === Image.Ready && b.status === Image.Ready
            onTriggered: { running = false; fx.grabToImage(r => {
                const sh = rootS.cfg.shaders[w.si].split("/").pop().replace(".frag", "")
                r.saveToFile(rootS.cfg.out + "/" + sh + "_" + String(w.frame).padStart(2, "0") + ".png")
                if (w.frame + 1 < rootS.cfg.steps.length) w.frame++
                else if (w.si + 1 < rootS.cfg.shaders.length) { w.frame = 0; w.si++ }
                else { console.log("TBDONE"); return }
                running = true
            }) }
        }
    }
}
