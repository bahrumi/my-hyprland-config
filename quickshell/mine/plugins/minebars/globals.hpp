#pragma once

#include <chrono>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
#include <hyprland/src/config/values/types/StringValue.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/FontWeightValue.hpp>

#include <optional>
#include <map>
#include "windowGlyph.hpp"

inline HANDLE PHANDLE = nullptr;

struct SHyprButton {
    std::string          cmd     = "";
    bool                 userfg  = false;
    CHyprColor           fgcol   = CHyprColor(0, 0, 0, 0);
    CHyprColor           bgcol   = CHyprColor(0, 0, 0, 0);
    float                size    = 10;
    std::string          icon    = "";
    CHyprColor           fromBg, toBg, fromFg, toFg;   // mine: transicao de cor do restyle
    WindowGlyph::Kind    glyph = WindowGlyph::Kind::Text;
    std::map<std::pair<int, int>, SP<Render::ITexture>> glyphTextures;
    SP<Render::ITexture> iconTex;
    float                iconScale = 0;
    CHyprColor           iconColor;
    std::string          iconFont;
};

class CHyprBar;

struct SGlobalState {
    std::vector<SHyprButton>  buttons;
    void*                     cursorOwner = nullptr;   // mine: barra que pos o cursor de redimensionar
    // mine: transicao das cores dos botoes (restyle com duration): os circulos sao redesenhados a cada quadro com a cor do momento
    bool                                  styling = false, styleFg = false, styleSampled = false;
    std::chrono::steady_clock::time_point styleStart;
    float                                 styleMs = 0;
    std::vector<WP<CHyprBar>> bars;
    uint32_t                  nobarRuleIdx      = 0;
    uint32_t                  barColorRuleIdx   = 0;
    uint32_t                  titleColorRuleIdx = 0;

    struct {
        SP<Config::Values::CColorValue>      barColor, textColor, inactiveButtonColor;
        SP<Config::Values::CIntValue>        barHeight;
        SP<Config::Values::CIntValue>        barTextSize;
        SP<Config::Values::CFontWeightValue> barTextWeight;
        SP<Config::Values::CIntValue>        barPadding;
        SP<Config::Values::CIntValue>        barButtonPadding;
        SP<Config::Values::CBoolValue>       barBlur, barTitleEnabled, barPartOfWindow, barPrecedenceOverBorder, enabled, iconOnHover, buttonsOnHover;
        SP<Config::Values::CStringValue>     barTextFont, barTextAlign, barButtonsAlignment, onDoubleClick;
        SP<Config::Values::CBoolValue>       genie;          // mine: lampada magica ao minimizar
        SP<Config::Values::CIntValue>        genieDuration;  // ms
        SP<Config::Values::CBoolValue>       detectCsd;      // mine: sem barra nas janelas que desenham os proprios botoes
        SP<Config::Values::CBoolValue>       glassEnabled;   // mine: vidro liquido atras das janelas (glass.cpp)
        SP<Config::Values::CStringValue>     glassTheme;     // "dark" ou "light"
        SP<Config::Values::CStringValue>     glassLayers;    // namespaces das camadas com vidro, separados por virgula (glassLayer.cpp)
        SP<Config::Values::CFloatValue>      glassBlur;      // forca do desfoque (0 = so distorcao)
        SP<Config::Values::CFloatValue>      glassRefraction; // quanto a borda puxa o fundo (x 50 px)
        SP<Config::Values::CFloatValue>      glassWindowBoost; // o corpo das janelas distorce isso a mais que as barras
        SP<Config::Values::CFloatValue>      glassRim;       // a linha clara da borda
        SP<Config::Values::CStringValue>     glassTint;      // "rrggbbaa": a tinta do vidro (vazio = o tom de glass_theme)
        SP<Config::Values::CStringValue>     glassRimColor;  // "rrggbbaa": a cor da linha da borda e do brilho (vazio = branco)
        SP<Config::Values::CIntValue>        glassDebug;     // 1 = anota o tempo de cada quadro em ~/.local/state/quickshell-mine/glass-frames.log
    } config;
};

inline UP<SGlobalState> g_pGlobalState;
