// Video e audio da pre-visualizacao (QtMultimedia so carrega quando um destes abre).
import QtQuick
import QtMultimedia

Item {
    id: pm
    property url source
    property bool video: true
    property string iconSrc
    MediaPlayer {
        id: mp
        source: pm.source
        videoOutput: vo
        audioOutput: AudioOutput {}
        onSourceChanged: if (source.toString() !== "") play()
    }
    VideoOutput { id: vo; anchors { fill: parent; bottomMargin: 52 } visible: pm.video }
    Image { visible: !pm.video; anchors.centerIn: parent; anchors.verticalCenterOffset: -26; width: 128; height: 128; source: pm.iconSrc; sourceSize: Qt.size(128, 128) }
    Item {
        anchors.bottom: parent.bottom
        width: parent.width; height: 52
        IconBtn {
            id: pb
            x: 14; anchors.verticalCenter: parent.verticalCenter
            icon: mp.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
            onClicked: mp.playbackState === MediaPlayer.PlayingState ? mp.pause() : mp.play()
        }
        Rectangle {
            id: bar
            anchors { left: pb.right; leftMargin: 12; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            height: 6; radius: 3
            color: Theme.fillHi
            Rectangle { width: mp.duration > 0 ? parent.width * mp.position / mp.duration : 0; height: parent.height; radius: 3; color: Theme.accent }
            MouseArea { anchors { fill: parent; margins: -8 } onClicked: m => { if (mp.duration > 0) mp.position = mp.duration * Math.max(0, Math.min(1, (m.x - 8) / bar.width)) } }
        }
    }
}
