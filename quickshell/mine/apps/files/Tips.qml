// Dica ao passar o mouse: guarda quem pediu; a janela dona do item desenha a dica (FilesWindow).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    property Item target: null
    property string text: ""
    function show(item: Item, t: string): void {
        if (t !== "") { target = item; text = t }
        else if (target === item) { target = null; text = "" }
    }
}
