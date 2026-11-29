// Icones da interface (Material Design Icons da Nerd Font, os mesmos do shell). Os arquivos usam os icones do tema (Mime.qml).
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    readonly property string family: "JetBrainsMono Nerd Font Propo"
    readonly property var map: ({
        home: 0xF02DC, folder: 0xF024B, folderOpen: 0xF0770, folderPlus: 0xF0257, file: 0xF0214, filePlus: 0xF0224,
        desktop: 0xF0AAB, download: 0xF01DA, docs: 0xF039E, images: 0xF02F9, music: 0xF075A, video: 0xF0567, trash: 0xF01B4,
        trashOut: 0xF0A7A, restore: 0xF0819, monitor: 0xF0379, usb: 0xF0553, disk: 0xF02CA, eject: 0xF01EA, star: 0xF04CE,
        starOutline: 0xF04D2, back: 0xF004D, forward: 0xF0054, up: 0xF005D, chevDown: 0xF0140, chevLeft: 0xF0141, chevRight: 0xF0142,
        chevUp: 0xF0143, grid: 0xF0570, list: 0xF0572, search: 0xF0349, sortAsc: 0xF04BC, sortDesc: 0xF04BD, eye: 0xF0208,
        eyeOff: 0xF0209, plus: 0xF0415, copy: 0xF018F, cut: 0xF0190, paste: 0xF0192, pencil: 0xF03EB, info: 0xF02FD, close: 0xF0156,
        check: 0xF012C, console: 0xF018D, refresh: 0xF0450, undo: 0xF054C, redo: 0xF044E, openNew: 0xF03CC, apps: 0xF003B,
        link: 0xF0337, lock: 0xF033E, dots: 0xF01D9, menu: 0xF035C, selectAll: 0xF0486, alert: 0xF0028, zoomIn: 0xF034B,
        zoomOut: 0xF034A, winMin: 0xF05B0, winMax: 0xF0293, play: 0xF040A, pause: 0xF03E4, history: 0xF02DA, templates: 0xF09ED, upload: 0xF0552, compact: 0xF0571
    })
    function g(n: string): string { return String.fromCodePoint(map[n] ?? 0xF0214) }
}
