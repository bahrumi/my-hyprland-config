#pragma once

#include <cairo/cairo.h>
#include <string_view>

// Geometria de apps/files/WinButtons.qml. Icones configurados pelo usuario continuam usando a fonte.
namespace WindowGlyph {
    enum class Kind { Text, Minimize, Maximize, Close };

    inline Kind fromIcon(std::string_view icon) {
        if (icon == "\U000F05B0") return Kind::Minimize;
        if (icon == "\U000F0293") return Kind::Maximize;
        if (icon == "\U000F0156") return Kind::Close;
        return Kind::Text;
    }

    inline void stroke(cairo_t* cr, Kind kind, double canvas, double size) {
        cairo_translate(cr, (canvas - size) / 2, (canvas - size) / 2);
        cairo_scale(cr, size / 10, size / 10);
        cairo_set_line_width(cr, 1.6);
        cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
        cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
        switch (kind) {
            case Kind::Minimize:
                cairo_move_to(cr, 1.5, 5); cairo_line_to(cr, 8.5, 5);
                break;
            case Kind::Maximize:
                cairo_move_to(cr, 4, 1.5); cairo_line_to(cr, 1.5, 1.5); cairo_line_to(cr, 1.5, 4);
                cairo_move_to(cr, 6, 1.5); cairo_line_to(cr, 8.5, 1.5); cairo_line_to(cr, 8.5, 4);
                cairo_move_to(cr, 8.5, 6); cairo_line_to(cr, 8.5, 8.5); cairo_line_to(cr, 6, 8.5);
                cairo_move_to(cr, 4, 8.5); cairo_line_to(cr, 1.5, 8.5); cairo_line_to(cr, 1.5, 6);
                break;
            case Kind::Close:
                cairo_move_to(cr, 2, 2); cairo_line_to(cr, 8, 8);
                cairo_move_to(cr, 8, 2); cairo_line_to(cr, 2, 8);
                break;
            case Kind::Text:
                return;
        }
        cairo_stroke(cr);
    }
}
