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

#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/desktop/view/window/WaylandBackend.hpp>
#undef private

#include "csd.hpp"
#include <hyprland/src/desktop/view/window/Window.hpp>

bool Csd::drawsOwn(PHLWINDOW window) {
    if (!window)
        return false;
    const auto WL = dynamic_cast<Desktop::View::CWaylandBackend*>(&window->backend());
    if (!WL)
        return false; // XWayland: sem como saber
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
