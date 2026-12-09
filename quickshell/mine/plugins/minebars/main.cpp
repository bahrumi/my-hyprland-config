#define WLR_USE_UNSTABLE

#include <unistd.h>

#include <any>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/config/lua/bindings/LuaBindingsInternal.hpp>
#include <hyprland/src/config/lua/types/LuaConfigColor.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <algorithm>

#include "barDeco.hpp"
#include "lookDeco.hpp"
#include "genie.hpp"
#include "glass.hpp"
#include "globals.hpp"

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

// Do NOT change this function.
APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

static void onNewWindow(PHLWINDOW window) {
    // mine: o visual final da janela para a foto do fechamento (lookDeco)
    if (!std::ranges::any_of(window->presentation().decorations(), [](const auto& d) { return d->getDisplayName() == "MineLook"; }))
        HyprlandAPI::addWindowDecoration(PHANDLE, window, Hyprutils::Memory::makeShared<CMineLook>(window));
    // mine: o vidro atras da janela e da barra (glass.cpp); desenha so com glass_enabled
    Glass::attach(window);

    if (std::ranges::any_of(window->presentation().decorations(), [](const auto& d) { return d->getDisplayName() == "Minebar"; }))
        return;

    auto bar = Hyprutils::Memory::makeShared<CHyprBar>(window);
    g_pGlobalState->bars.emplace_back(bar);
    bar->m_self = bar;
    HyprlandAPI::addWindowDecoration(PHANDLE, window, bar);
    bar->updateRules();
}

static void onPreConfigReload() {
    g_pGlobalState->buttons.clear();
}

static void onConfigReloaded() {
    for (auto& b : g_pGlobalState->bars) {
        if (!b)
            continue;

        b->onConfigReloaded();
    }
}

static void onUpdateWindowRules(PHLWINDOW window) {
    const auto BARIT = std::find_if(g_pGlobalState->bars.begin(), g_pGlobalState->bars.end(), [window](const auto& bar) { return bar->getOwner() == window; });

    if (BARIT == g_pGlobalState->bars.end())
        return;

    (*BARIT)->updateRules();
    window->updateWindowData();
}

int newLuaButton(lua_State* L) {
    if (!lua_istable(L, 1))
        return Config::Lua::Bindings::Internal::configError(L, "add_button: expected a table { bg_color, fg_color, size, icon, action }");

    SHyprButton button;

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "bg_color");

        Config::Lua::CLuaConfigColor parser(0);
        auto                         err = parser.parse(L);
        if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
            return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse bg_color");

        button.bgcol = parser.parsed();
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "fg_color");

        Config::Lua::CLuaConfigColor parser(0);
        auto                         err = parser.parse(L);
        if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
            return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse fg_color");

        button.userfg = true;
        button.fgcol = parser.parsed();
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "size");

        if (!lua_isnumber(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: size must be an integer");

        button.size = lua_tointeger(L, -1);
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "icon");

        if (!lua_isstring(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: icon must be a string");

        button.icon = lua_tostring(L, -1);
        button.glyph = WindowGlyph::fromIcon(button.icon);
    }

    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

        lua_getfield(L, 1, "action");

        if (!lua_isstring(L, -1))
            return Config::Lua::Bindings::Internal::configError(L, "add_button: action must be a string");

        button.cmd = lua_tostring(L, -1);
    }

    button.fromBg = button.toBg = button.bgcol;
    button.fromFg = button.toFg = button.fgcol;
    g_pGlobalState->buttons.push_back(std::move(button));

    for (auto& bar : g_pGlobalState->bars)
        if (bar)
            bar->damageEntire();

    return 0;
}

// mine: troca ao vivo a cor de todos os botoes (hyprctl eval), sem recarregar a config: o shell segue a paleta do wallpaper.
// { bg_color = "...", fg_color = "...", index = n, duration = ms }, todos opcionais
int restyleLua(lua_State* L) {
    if (!lua_istable(L, 1))
        return Config::Lua::Bindings::Internal::configError(L, "restyle: expected a table { bg_color, fg_color }");

    std::optional<CHyprColor> colors[2];
    const char*               FIELDS[2] = {"bg_color", "fg_color"};
    for (int i = 0; i < 2; i++) {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });
        lua_getfield(L, 1, FIELDS[i]);
        if (lua_isnil(L, -1))
            continue;
        Config::Lua::CLuaConfigColor parser(0);
        if (parser.parse(L).errorCode != Config::Lua::PARSE_ERROR_OK)
            return Config::Lua::Bindings::Internal::configError(L, "restyle: failed to parse a color");
        colors[i] = parser.parsed();
    }

    // index (opcional, 1 = o primeiro botao adicionado): so aquele botao
    int index = 0;
    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });
        lua_getfield(L, 1, "index");
        if (lua_isnumber(L, -1))
            index = sc<int>(lua_tointeger(L, -1));
    }

    // duration (opcional, ms): a cor anda da atual ate a nova nesse tempo (a mesma fusao de cores do shell)
    float duration = 0;
    {
        Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });
        lua_getfield(L, 1, "duration");
        if (lua_isnumber(L, -1))
            duration = sc<float>(lua_tonumber(L, -1));
    }

    for (size_t i = 0; i < g_pGlobalState->buttons.size(); i++) {
        if (index > 0 && sc<int>(i) + 1 != index)
            continue;
        auto& b  = g_pGlobalState->buttons[i];
        b.fromBg = b.bgcol;
        b.fromFg = b.fgcol;
        b.toBg   = colors[0].value_or(b.bgcol);
        b.toFg   = colors[1].value_or(b.fgcol);
        if (colors[1])
            b.userfg = true;
        if (duration <= 0) {
            b.bgcol = b.toBg;
            b.fgcol = b.toFg;
        }
    }
    if (duration > 0) {
        g_pGlobalState->styleSampled = false;
        g_pGlobalState->styling    = true;
        g_pGlobalState->styleFg    = g_pGlobalState->styleFg || colors[1].has_value();
        g_pGlobalState->styleStart = std::chrono::steady_clock::now();
        g_pGlobalState->styleMs    = duration;
    }
    for (auto& b : g_pGlobalState->bars) {
        if (!b)
            continue;
        b->damageEntire();
    }
    return 0;
}

int setLuaTitle(lua_State* L) {
    const auto WINDOW = Config::Lua::Bindings::Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.minebars.set_title");
    if (!WINDOW)
        return Config::Lua::Bindings::Internal::configError(L, "hl.plugin.minebars.set_title: expected a window");

    const auto BARIT = std::ranges::find_if(g_pGlobalState->bars, [&WINDOW](const auto& bar) { return bar && bar->getOwner() == WINDOW; });
    if (BARIT == g_pGlobalState->bars.end())
        return Config::Lua::Bindings::Internal::configError(L, "hl.plugin.minebars.set_title: the window has no bar");

    (*BARIT)->setTitle(lua_isnoneornil(L, 2) ? std::nullopt : std::optional<std::string>{luaL_checkstring(L, 2)});
    return 0;
}

// mine: hl.plugin.minebars.genie_targets(instancia, { ["0x..."] = { x, y, size }, default = { x, y, size } }): onde fica o icone de
// cada janela na dock (coordenadas globais logicas). Cada dock manda o proprio conjunto, que substitui o anterior dela
int genieTargetsLua(lua_State* L) {
    const std::string INSTANCE = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    std::unordered_map<std::string, Genie::STarget> targets;
    lua_pushnil(L);
    while (lua_next(L, 2)) {
        if (lua_type(L, -2) == LUA_TSTRING && lua_istable(L, -1)) {
            Genie::STarget t;
            lua_getfield(L, -1, "x");
            t.x = lua_tonumber(L, -1);
            lua_pop(L, 1);
            lua_getfield(L, -1, "y");
            t.y = lua_tonumber(L, -1);
            lua_pop(L, 1);
            lua_getfield(L, -1, "size");
            t.size = lua_tonumber(L, -1);
            lua_pop(L, 1);
            targets[lua_tostring(L, -2)] = t;
        }
        lua_pop(L, 1);
    }
    Genie::setTargets(INSTANCE, std::move(targets));
    return 0;
}

int maximizeLua(lua_State* L) {
    const auto win = lua_isnoneornil(L, 1) ? Desktop::focusState()->window() : Config::Lua::Bindings::Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.minebars.maximize");
    if (!validMapped(win) || !g_pGlobalState->config.enabled->value())
        return 0;
    for (const auto& bar : g_pGlobalState->bars) {
        if (bar && bar->getOwner() == win) {
            bar->toggleMaximized();
            break;
        }
    }
    return 0;
}

// mine: hl.plugin.minebars.minimize([janela]): minimizar com a lampada magica (sem janela: a que tem o foco)
int minimizeLua(lua_State* L) {
    const auto WINDOW = lua_isnoneornil(L, 1) ? Desktop::focusState()->window() : Config::Lua::Bindings::Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.minebars.minimize");
    if (!WINDOW)
        return Config::Lua::Bindings::Internal::configError(L, "hl.plugin.minebars.minimize: expected a window");
    Genie::minimize(WINDOW);
    return 0;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    const std::string HASH        = __hyprland_api_get_hash();
    const std::string CLIENT_HASH = __hyprland_api_get_client_hash();

    if (HASH != CLIENT_HASH) {
        HyprlandAPI::addNotification(PHANDLE, "[minebars] Failure in initialization: Version mismatch (headers ver is not equal to running hyprland ver)",
                                     CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
        throw std::runtime_error("[hb] Version mismatch");
    }

    g_pGlobalState                    = makeUnique<SGlobalState>();
    g_pGlobalState->nobarRuleIdx      = Desktop::Rule::windowEffects()->registerEffect("minebars:no_bar");
    g_pGlobalState->barColorRuleIdx   = Desktop::Rule::windowEffects()->registerEffect("minebars:bar_color");
    g_pGlobalState->titleColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("minebars:title_color");

    static auto P  = Event::bus()->m_events.window.open.listen([&](PHLWINDOW w) { onNewWindow(w); });
    // o evento de fechamento chega antes da foto que o Hyprland anima: so essa foto usa a copia do visual
    static auto PCLOSE = Event::bus()->m_events.window.close.listen([&](PHLWINDOW w) {
        for (const auto& d : w->presentation().decorations())
            if (const auto LOOK = dynamic_cast<CMineLook*>(d.get()))
                LOOK->m_closing = true;
    });
    static auto P3 = Event::bus()->m_events.window.updateRules.listen([&](PHLWINDOW w) { onUpdateWindowRules(w); });

    g_pGlobalState->config.barColor            = makeShared<Config::Values::CColorValue>("plugin:minebars:bar_color", "Change the bar color", 0x88333333);
    g_pGlobalState->config.textColor           = makeShared<Config::Values::CColorValue>("plugin:minebars:col.text", "Change the text color", 0xffffffff);
    g_pGlobalState->config.inactiveButtonColor = makeShared<Config::Values::CColorValue>(
        "plugin:minebars:inactive_button_color", "Change the inactive button's color. 0x00000000 means unset", 0x00000000);
    g_pGlobalState->config.barHeight       = makeShared<Config::Values::CIntValue>("plugin:minebars:bar_height", "Change the bar's height", 15);
    g_pGlobalState->config.barTextSize     = makeShared<Config::Values::CIntValue>("plugin:minebars:bar_text_size", "Change the bar's text size", 10);
    g_pGlobalState->config.barTextWeight   = makeShared<Config::Values::CFontWeightValue>("plugin:minebars:bar_text_weight", "Bar's title text weight (e.g. \"bold\" or an integer 100-1000)", 400);
    g_pGlobalState->config.barTitleEnabled = makeShared<Config::Values::CBoolValue>("plugin:minebars:bar_title_enabled", "Whether to enable titles in the bar", true);
    g_pGlobalState->config.barBlur         = makeShared<Config::Values::CBoolValue>("plugin:minebars:bar_blur", "Whether to enable blur of the bar", false);
    g_pGlobalState->config.barTextFont     = makeShared<Config::Values::CStringValue>("plugin:minebars:bar_text_font", "Bar's text font", "Sans");
    g_pGlobalState->config.barTextAlign    = makeShared<Config::Values::CStringValue>("plugin:minebars:bar_text_align", "Bar's text alignment", "center");
    g_pGlobalState->config.barPartOfWindow =
        makeShared<Config::Values::CBoolValue>("plugin:minebars:bar_part_of_window", "Whether the bar is a part of the window (reserves space)", true);
    g_pGlobalState->config.barPrecedenceOverBorder =
        makeShared<Config::Values::CBoolValue>("plugin:minebars:bar_precedence_over_border", "Whether the bar is before, or after the border", false);
    g_pGlobalState->config.barButtonsAlignment = makeShared<Config::Values::CStringValue>("plugin:minebars:bar_buttons_alignment", "Alignment of the bar buttons", "right");
    g_pGlobalState->config.barPadding          = makeShared<Config::Values::CIntValue>("plugin:minebars:bar_padding", "Padding of the bar", 7);
    g_pGlobalState->config.barButtonPadding    = makeShared<Config::Values::CIntValue>("plugin:minebars:bar_button_padding", "Padding of the bar buttons", 5);
    g_pGlobalState->config.enabled             = makeShared<Config::Values::CBoolValue>("plugin:minebars:enabled", "Whether bars are enabled", true);
    g_pGlobalState->config.iconOnHover         = makeShared<Config::Values::CBoolValue>("plugin:minebars:icon_on_hover", "Whether to use an icon on hover of the buttons", false);
    g_pGlobalState->config.buttonsOnHover      = makeShared<Config::Values::CBoolValue>(
        "plugin:minebars:buttons_on_hover", "Whether the buttons are only drawn while the cursor is over the bar", false);
    g_pGlobalState->config.onDoubleClick       = makeShared<Config::Values::CStringValue>("plugin:minebars:on_double_click", "Action to execute on double click of the bar", "");
    g_pGlobalState->config.genie               = makeShared<Config::Values::CBoolValue>("plugin:minebars:genie", "Genie effect when minimizing and restoring", true);
    g_pGlobalState->config.genieDuration       = makeShared<Config::Values::CIntValue>("plugin:minebars:genie_duration", "Genie effect duration (ms)", 520);
    g_pGlobalState->config.detectCsd           = makeShared<Config::Values::CBoolValue>("plugin:minebars:detect_csd", "No bar on windows that draw their own controls", true);
    g_pGlobalState->config.glassEnabled        = makeShared<Config::Values::CBoolValue>("plugin:minebars:glass_enabled", "Liquid glass behind windows", false);
    g_pGlobalState->config.glassTheme          = makeShared<Config::Values::CStringValue>("plugin:minebars:glass_theme", "Glass tone: dark or light", "dark");
    g_pGlobalState->config.glassLayers         = makeShared<Config::Values::CStringValue>("plugin:minebars:glass_layers", "Layer namespaces with glass, comma separated", "");
    // mine: o que o shell regula nas configuracoes; os padroes sao os valores testados com o usuario
    g_pGlobalState->config.glassBlur        = makeShared<Config::Values::CFloatValue>("plugin:minebars:glass_blur", "Glass blur strength (0 = refraction only)", 1.0F);
    g_pGlobalState->config.glassRefraction  = makeShared<Config::Values::CFloatValue>("plugin:minebars:glass_refraction", "Glass edge refraction strength", 2.0F);
    g_pGlobalState->config.glassWindowBoost = makeShared<Config::Values::CFloatValue>("plugin:minebars:glass_window_boost", "Extra refraction behind window bodies", 1.6F);
    g_pGlobalState->config.glassRim         = makeShared<Config::Values::CFloatValue>("plugin:minebars:glass_rim", "Glass edge highlight strength", 0.18F);
    g_pGlobalState->config.glassTint        = makeShared<Config::Values::CStringValue>("plugin:minebars:glass_tint", "Glass tint rrggbbaa (empty = theme tone)", "");
    g_pGlobalState->config.glassRimColor    = makeShared<Config::Values::CStringValue>("plugin:minebars:glass_rim_color", "Glass rim color rrggbbaa (empty = white)", "");
    g_pGlobalState->config.glassDebug       = makeShared<Config::Values::CIntValue>("plugin:minebars:glass_debug", "Log frame timings (1 = on)", 0);

    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.textColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.inactiveButtonColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barHeight);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextSize);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextWeight);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTitleEnabled);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barBlur);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextFont);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barTextAlign);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPartOfWindow);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPrecedenceOverBorder);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barButtonsAlignment);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barPadding);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.barButtonPadding);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.enabled);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.iconOnHover);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.buttonsOnHover);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.onDoubleClick);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.genie);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.genieDuration);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.detectCsd);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassEnabled);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassTheme);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassLayers);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassBlur);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassRefraction);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassWindowBoost);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassRim);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassTint);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassRimColor);
    HyprlandAPI::addConfigValueV2(PHANDLE, g_pGlobalState->config.glassDebug);

    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "add_button", ::newLuaButton);
    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "set_title", ::setLuaTitle);
    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "restyle", ::restyleLua);
    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "genie_targets", ::genieTargetsLua);
    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "minimize", ::minimizeLua);
    HyprlandAPI::addLuaFunction(PHANDLE, "minebars", "maximize", ::maximizeLua);
    Genie::init();
    Glass::init();

    static auto P4 = Event::bus()->m_events.config.preReload.listen([&] { onPreConfigReload(); });
    static auto P5 = Event::bus()->m_events.config.reloaded.listen([&] { onConfigReloaded(); });

    // A primeira barra desenhada amostra a paleta para toda a passada deste monitor.
    static auto preRender = Event::bus()->m_events.render.pre.listen([](PHLMONITOR) { g_pGlobalState->styleSampled = false; });

    // add deco to existing windows
    for (auto& w : Desktop::windowState()->windows()) {
        if (w->isHidden() || !validMapped(w))
            continue;

        onNewWindow(w);
    }

    HyprlandAPI::reloadConfig();

    return {"minebars", "Barra de botoes das janelas tradicionais do shell mine (derivada do hyprbars)", "mine, a partir do hyprbars de Vaxry", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    for (auto& m : State::monitorState()->monitors())
        m->m_scheduledRecalc = true;

    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineBarPassElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineLookPassElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineGlassPassElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineGlassLayerPassElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineGlassLayerCompositeElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CMineGlassSnapshotElement");
    Genie::clear();
    Glass::exit();
    if (g_pGlobalState->cursorOwner)   // a barra dona do cursor ainda travava a troca de cursor dos apps
        g_pInputManager->m_cursorImageOverridden = false;

    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->barColorRuleIdx);
    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->titleColorRuleIdx);
    Desktop::Rule::windowEffects()->unregisterEffect(g_pGlobalState->nobarRuleIdx);
}
