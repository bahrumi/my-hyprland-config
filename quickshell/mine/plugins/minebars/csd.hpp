#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/desktop/DesktopTypes.hpp>

// mine: a janela desenha os proprios botoes? Pelo pedido que o app fez ao compositor nos protocolos de decoracao do Wayland:
// xdg-decoration (o padrao) ou o antigo do KDE (o GTK3 usa). Pediu "client side", ou nao conhece nenhum dos dois (GTK4/libadwaita),
// = desenha os proprios. Apps X11 (XWayland) ficam de fora: a dica deles (_MOTIF_WM_HINTS) nao chega aos plugins
namespace Csd {
    bool drawsOwn(PHLWINDOW window);
}
