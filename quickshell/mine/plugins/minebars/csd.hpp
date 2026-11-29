#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/desktop/DesktopTypes.hpp>

#include <optional>

// mine: a janela desenha os proprios botoes (ou nao quer moldura)? Pelo pedido que o app fez ao compositor nos protocolos de decoracao
// do Wayland: xdg-decoration (o padrao) ou o antigo do KDE (o GTK3 usa). Pediu "client side", ou nao conhece nenhum dos dois
// (GTK4/libadwaita) = desenha os proprios. No X11, a dica _MOTIF_WM_HINTS sem decoracoes (lida direto do servidor X)
namespace Csd {
    bool                drawsOwn(PHLWINDOW window);
    // a conferencia de cada quadro: so Wayland (barata); X11 fica para o drawsOwn, que pergunta ao servidor X
    std::optional<bool> cheap(PHLWINDOW window);
    // o app escolhe: a quem pediu "client side" no xdg-decoration, a resposta passa a ser "client side" (o Hyprland responde
    // "server side" a todos, e os que obedecem, como o Zed, ficavam sem botoes e sem a Minebar)
    void                honor(PHLWINDOW window);
    // janela embutida: X11 transitoria e sem moldura (o jogo dentro do painel Jogo do Godot). Devolve a janela-mae, ou nada
    PHLWINDOW           embeddedParent(PHLWINDOW window);
}
