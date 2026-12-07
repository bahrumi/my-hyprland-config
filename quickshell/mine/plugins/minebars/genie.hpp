#pragma once

#define WLR_USE_UNSTABLE

#include <string>
#include <unordered_map>
#include <hyprland/src/desktop/DesktopTypes.hpp>

// mine: lampada magica (genie). Minimizar escorre a janela ate o icone dela na dock e so entao a manda para o workspace especial
// "min"; sair dele faz o caminho de volta. O shell informa onde cada icone esta (genie_targets, por endereco de janela)
namespace Genie {
    struct STarget {
        double x = 0, y = 0, size = 0; // centro e lado do icone, em coordenadas globais logicas
    };

    // cada dock (barra e tela) manda o proprio conjunto; "default" e o centro da dock, para janelas sem icone
    void setTargets(const std::string& instance, std::unordered_map<std::string, STarget>&& targets);
    // anima e manda para special:min (sem o efeito, ou sem para onde ir, manda direto)
    void minimize(PHLWINDOW window);
    // a janela esta escorrendo (ou parada) no funil (o vidro sai do caminho)
    bool active(PHLWINDOW window);
    void init();
    void clear();
}
