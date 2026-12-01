// O campo de busca mantem o foco enquanto as setas percorrem a lista.
import QtQuick
import qs.config
import qs.ui

ListView {
    id: list
    required property string query
    required property bool searching
    required property var pageIcon
    signal picked(var entry)
    clip: true
    spacing: SetK.xs
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    onModelChanged: { currentIndex = model?.length ? 0 : -1; positionViewAtBeginning() }
    function move(step) {
        if (!count) return
        currentIndex = Math.max(0, Math.min(count - 1, currentIndex + step))
        positionViewAtIndex(currentIndex, ListView.Contain)
    }
    function activate() {
        if (currentIndex >= 0 && currentIndex < count) picked(model[currentIndex])
    }
    UiText {
        width: list.width; visible: !list.count && !list.searching && list.query.trim() !== ""
        text: "Nenhuma opção encontrada. Tente o nome de uma página ou do ajuste."
        color: Theme.muted; wrapMode: Text.Wrap
    }
    delegate: Rectangle {
        id: row
        required property int index
        required property var modelData
        width: ListView.view.width; height: 56; radius: SetK.innerRadius
        color: ListView.isCurrentItem ? Theme.tint(0.16) : pointer.containsMouse ? Theme.fillHi : Theme.fill
        UiIcon {
            id: icon
            x: SetK.lg; anchors.verticalCenter: parent.verticalCenter
            name: list.pageIcon(row.modelData.page); size: 18
            color: row.ListView.isCurrentItem ? Theme.accent : Theme.muted
        }
        Column {
            anchors { left: icon.right; leftMargin: SetK.md; right: arrow.left; rightMargin: SetK.md; verticalCenter: parent.verticalCenter }
            spacing: 3
            UiText { width: parent.width; text: row.modelData.label || row.modelData.card; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.pixelSize: SetK.fRow; font.weight: Font.Medium }
            UiText {
                width: parent.width; textFormat: Text.PlainText; elide: Text.ElideRight
                text: row.modelData.pageLabel + (row.modelData.label && row.modelData.card !== row.modelData.pageLabel ? "  ›  " + row.modelData.card : "")
                    + (row.modelData.desc ? "  ·  " + row.modelData.desc : "")
                color: Theme.muted; font.pixelSize: SetK.fDesc
            }
        }
        UiIcon { id: arrow; anchors { right: parent.right; rightMargin: SetK.lg; verticalCenter: parent.verticalCenter } name: "chevRight"; size: 16; color: Theme.muted }
        MouseArea { id: pointer; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.picked(row.modelData) }
    }
}
