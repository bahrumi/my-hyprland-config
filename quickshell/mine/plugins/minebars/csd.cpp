// os quatro dados ficam em membros privados (o recurso do backend Wayland, o do toplevel e os mapas dos dois protocolos). O truque
// de acesso vale so para os cabecalhos abaixo; a biblioteca padrao entra antes, senao ela tambem e afetada
#include <any>
#include <array>
#include <chrono>
#include <cstdint>
#include <expected>
#include <format>
#include <functional>
#include <list>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <span>
#include <sstream>
#include <string>
#include <unordered_map>
#include <utility>
#include <variant>
#include <vector>

#include <cstdlib>
#include <cinttypes>
#include <xcb/xcb.h>
#include <xcb/res.h>
#include <xcb/xfixes.h>
#include <xcb/composite.h>
#include <xcb/xcb_errors.h>
#include <xcb/xcb_icccm.h>

#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/desktop/view/window/WaylandBackend.hpp>
#include <hyprland/src/desktop/view/window/X11Backend.hpp>
#include <hyprland/src/xwayland/XWayland.hpp>
#undef private

#include "csd.hpp"
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>

// X11: a dica _MOTIF_WM_HINTS (o Hyprland le, mas nao guarda). Pedir as decoracoes (flag 2) com zero = sem moldura: janelas sem borda
// (as do jogo embutido no editor do Godot, apps Electron sem moldura como o Codex). Uma ida e volta ao servidor X: so em updateRules
static bool x11NoDecorations(Desktop::View::CX11Backend* xb) {
    const auto XS = xb->m_xwaylandSurface.lock();
    if (!XS || !g_pXWayland || !g_pXWayland->m_wm)
        return false;
    if (XS->m_overrideRedirect)
        return true; // nunca decorada
    xcb_connection_t* conn = g_pXWayland->m_wm->getConnection();
    const auto        ATOM = HYPRATOMS.find("_MOTIF_WM_HINTS");
    if (!conn || ATOM == HYPRATOMS.end() || !ATOM->second)
        return false;
    const auto                cookie = xcb_get_property(conn, 0, XS->m_xID, ATOM->second, XCB_ATOM_ANY, 0, 5);
    xcb_get_property_reply_t* reply  = xcb_get_property_reply(conn, cookie, nullptr);
    if (!reply)
        return false;
    bool none = false;
    if (reply->format == 32 && xcb_get_property_value_length(reply) >= 12) {
        const auto* v = sc<const uint32_t*>(xcb_get_property_value(reply));
        none          = (v[0] & 2) && v[2] == 0; // flags com MWM_HINTS_DECORATIONS, decorations = 0
    }
    free(reply);
    return none;
}

std::optional<bool> Csd::cheap(PHLWINDOW window) {
    if (!window || dynamic_cast<Desktop::View::CX11Backend*>(&window->backend()))
        return std::nullopt; // X11: so no drawsOwn
    return drawsOwn(window);
}

bool Csd::drawsOwn(PHLWINDOW window) {
    if (!window)
        return false;
    if (const auto XB = dynamic_cast<Desktop::View::CX11Backend*>(&window->backend()))
        return x11NoDecorations(XB);
    const auto WL = dynamic_cast<Desktop::View::CWaylandBackend*>(&window->backend());
    if (!WL)
        return false;
    // xdg-decoration: 1 = o app desenha, 2 = o compositor desenha, 0 = deixou para o compositor
    if (const auto XDG = WL->m_resource.lock(); XDG && PROTO::xdgDecoration) {
        if (const auto TOP = XDG->m_toplevel.lock(); TOP && TOP->m_resource) {
            const auto& MAP = PROTO::xdgDecoration->m_decorations;
            if (const auto IT = MAP.find(TOP->m_resource->resource()); IT != MAP.end() && IT->second)
                return IT->second->mostRecentlyRequested == 1;
        }
    }
    // KDE (GTK3): 1 = o app desenha, 2 = o compositor desenha
    if (const auto SURF = window->backend().surface(); SURF && PROTO::serverDecorationKDE) {
        for (const auto& d : PROTO::serverDecorationKDE->m_decos)
            if (d && d->m_surf == SURF)
                return d->m_mostRecentlyRequested == 1;
    }
    return true; // nao conhece nenhum dos dois: GTK4/libadwaita, que sempre desenha o proprio cabecalho
}

void Csd::honor(PHLWINDOW window) {
    const auto WL  = window ? dynamic_cast<Desktop::View::CWaylandBackend*>(&window->backend()) : nullptr;
    const auto XDG = WL ? WL->m_resource.lock() : nullptr;
    const auto TOP = XDG ? XDG->m_toplevel.lock() : nullptr;
    if (!TOP || !TOP->m_resource || !PROTO::xdgDecoration)
        return;
    const auto& MAP = PROTO::xdgDecoration->m_decorations;
    const auto  IT  = MAP.find(TOP->m_resource->resource());
    if (IT == MAP.end() || !IT->second || !IT->second->m_resource)
        return;
    const auto& DECO = IT->second;
    if (DECO->mostRecentlyRequested != ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE || DECO->mostRecentlySent == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE)
        return;
    // a resposta da decoracao so vale com o configure seguinte da superficie (o protocolo junta os dois)
    DECO->m_resource->sendConfigure(ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE);
    DECO->mostRecentlySent = ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
    XDG->scheduleConfigure();
}

PHLWINDOW Csd::embeddedParent(PHLWINDOW window) {
    const auto XB = window ? dynamic_cast<Desktop::View::CX11Backend*>(&window->backend()) : nullptr;
    const auto XS = XB ? XB->m_xwaylandSurface.lock() : nullptr;
    if (!XS || !XS->m_transient || !XS->m_parent || !x11NoDecorations(XB))
        return nullptr;
    const auto PARENT = XS->m_parent.lock();
    for (const auto& w : Desktop::windowState()->windows()) {
        const auto PB = w ? dynamic_cast<Desktop::View::CX11Backend*>(&w->backend()) : nullptr;
        if (PB && PB->m_xwaylandSurface.lock() == PARENT)
            return w;
    }
    return nullptr;
}
