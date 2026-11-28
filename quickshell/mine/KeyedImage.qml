// Conserva a textura durante a troca entre duas fontes da mesma imagem (original e miniatura).
import QtQuick

Image {
    id: img
    property string contentKey: ""
    property string loadedKey: ""
    retainWhileLoading: contentKey !== ""
    readonly property bool hasPixels: status === Image.Ready
        || (status === Image.Loading && contentKey !== "" && loadedKey === contentKey)
    onStatusChanged: {
        if (status === Image.Ready) loadedKey = contentKey
        else if (status !== Image.Loading) loadedKey = ""
    }
}
