#include "barDeco.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/state/LayerState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/desktop/view/window/WindowFullscreenPolicy.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/helpers/MiscFunctions.hpp>
#include <hyprland/src/keybinds/Manager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/animation/AnimationTree.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/config/supplementary/executor/Executor.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include "globals.hpp"
#include "BarPassElement.hpp"
#include "genie.hpp"
#include "csd.hpp"
#include "glass.hpp"

#include <hyprland/src/layout/space/Space.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <climits>

using namespace Render::GL;

static CHyprColor configColor(Config::INTEGER color) {
    return CHyprColor{sc<uint64_t>(color)};
}

CHyprBar::CHyprBar(PHLWINDOW pWindow) : IHyprWindowDecoration(pWindow) {
    m_pWindow = pWindow;

    const auto PMONITOR         = pWindow->m_monitor.lock();
    PMONITOR->m_scheduledRecalc = true;

    // Usa o mesmo destino do botao da Minebar para o pedido nativo desta janela.
    m_clientStateRequest = pWindow->backend().m_events.stateRequest.listen([this](Desktop::View::SBackendStateRequest req) {
        const auto win = m_pWindow.lock();
        if (!g_pGlobalState->config.enabled->value() || !validMapped(win))
            return;
        if (req.minimized.value_or(false))
            Genie::minimize(win);   // com a lampada magica, se ligada
        if (!req.maximized.has_value() || !m_bMaxHeld)
            return;
        if (!win->fullscreenPolicy().requestSuppression().maximize) {
            m_bMaxHeld = false;
            syncMaximize();
            return;
        }
        // mine: o estado de maximizado que o app enxerga fica trocado (o Qt ja nasce "maximizado" para si e manda maximizar
        // tambem para restaurar; medido com um log no plugin), entao o botao do proprio app alterna: maximizar alterna sempre, e
        // restaurar uma janela normal tambem (o app achava que estava maximizado), menos logo depois de abrir, quando o app so
        // arruma o estado dele. Um pedido repetido logo em seguida nao desfaz o primeiro
        const auto now = std::chrono::steady_clock::now();
        if (now - m_lastMaxRequest < std::chrono::milliseconds(300))
            return;
        m_lastMaxRequest = now;
        if (*req.maximized || m_restoreBox || now - m_created > std::chrono::milliseconds(1500))
            toggleMaximized();
    });

    // Uma janela ja mapeada pode ganhar ou perder o pai ou se tornar modal.
    m_clientTraitsChanged = pWindow->backend().m_events.traitsChanged.listen([this](Desktop::View::SBackendTraits) {
        if (validMapped(m_pWindow))
            updateRules();
    });

    // button events
    m_pMouseButtonCallback = Event::bus()->m_events.input.mouse.button.listen([&](IPointer::SButtonEvent e, Event::SCallbackInfo& info) { onMouseButton(info, e); });
    m_pTouchDownCallback   = Event::bus()->m_events.input.touch.down.listen([&](ITouch::SDownEvent e, Event::SCallbackInfo& info) { onTouchDown(info, e); });
    m_pTouchUpCallback     = Event::bus()->m_events.input.touch.up.listen([&](ITouch::SUpEvent e, Event::SCallbackInfo& info) { onTouchUp(info, e); });

    // move events
    m_pTouchMoveCallback = Event::bus()->m_events.input.touch.motion.listen([&](ITouch::SMotionEvent e, Event::SCallbackInfo& info) { onTouchMove(info, e); });
    m_pMouseMoveCallback = Event::bus()->m_events.input.mouse.move.listen([&](Vector2D c, Event::SCallbackInfo& info) { onMouseMove(c); });

    Animation::mgr()->createAnimation(configColor(g_pGlobalState->config.barColor->value()), m_cRealBarColor, Config::animationTree()->getAnimationPropertyConfig("border"),
                                      pWindow, AVARDAMAGE_NONE);
    m_cRealBarColor->setUpdateCallback([&](auto) { damageEntire(); });

    // mine: nasce com a gelatina presa: abrir e centralizar nao balancam (solta so no arrasto do usuario, syncWobble)
    if (const auto PW = m_pWindow.lock()) {
        PW->m_ruleApplicator->noWobble().set(true, Desktop::Types::PRIORITY_LAYOUT);
        m_bWobbleHeld = true;
    }
    syncMaximize();
}

CHyprBar::~CHyprBar() {
    std::erase(g_pGlobalState->bars, m_self);
    if (m_bWobbleHeld)
        if (const auto PWINDOW = m_pWindow.lock())
            PWINDOW->m_ruleApplicator->noWobble().unset(Desktop::Types::PRIORITY_LAYOUT);
    if (m_bMaxHeld)
        if (const auto PWINDOW = m_pWindow.lock()) {
            auto sup     = PWINDOW->fullscreenPolicy().requestSuppression();
            sup.maximize = false;
            PWINDOW->fullscreenPolicy().setRequestSuppression(sup);
        }
    if (m_bEmbedHeld)
        if (const auto PWINDOW = m_pWindow.lock()) {
            PWINDOW->m_ruleApplicator->borderSize().unset(Desktop::Types::PRIORITY_LAYOUT);
            PWINDOW->m_ruleApplicator->noShadow().unset(Desktop::Types::PRIORITY_LAYOUT);
            PWINDOW->m_ruleApplicator->noAnim().unset(Desktop::Types::PRIORITY_LAYOUT);
        }
    if (g_pGlobalState->cursorOwner == this)   // mine: a janela fechou com o cursor da barra
        releaseCursor();
}

SDecorationPositioningInfo CHyprBar::getPositioningInfo() {
    const auto                 HEIGHT     = g_pGlobalState->config.barHeight->value();
    const auto                 ENABLED    = g_pGlobalState->config.enabled->value();
    const auto                 PRECEDENCE = g_pGlobalState->config.barPrecedenceOverBorder->value();

    if (m_hidden || !ENABLED)
        return {};
    SDecorationPositioningInfo info;
    info.policy         = DECORATION_POSITION_STICKY;
    info.edges          = DECORATION_EDGE_TOP;
    info.priority       = PRECEDENCE ? 10005 : 5000;
    info.reserved       = true;
    info.desiredExtents = {{0, sc<int>(HEIGHT)}, {0, 0}};
    return info;
}

void CHyprBar::onPositioningReply(const SDecorationPositioningReply& reply) {
    if (reply.assignedGeometry.size() != m_bAssignedBox.size())
        m_bWindowSizeChanged = true;

    m_bAssignedBox = reply.assignedGeometry;
}

std::string CHyprBar::getDisplayName() {
    return "Minebar";   // mine: nome proprio (o hyprbars, se carregado junto, nao impede a nossa)
}

bool CHyprBar::inputIsValid() {
    if (!g_pGlobalState->config.enabled->value() || m_hidden)
        return false;

    if (g_pSeatManager->m_seatGrab && !g_pSeatManager->m_seatGrab->accepts(m_pWindow->wlSurface()->resource()))
        return false;

    const auto MOUSE    = g_pInputManager->getMouseCoordsInternal();
    auto       PMONITOR = Desktop::focusState()->monitor();

    if (!PMONITOR)
        return false;

    Desktop::CViewHitTester hitTester{*Desktop::viewState()};

    const auto              WINDOWATCURSOR = hitTester.windowAt(MOUSE, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);

    auto                    focusState = Desktop::focusState();
    auto                    window     = focusState->window();

    // The focused window's bar can sit under another window, and a press there
    // belongs to that window.
    if (WINDOWATCURSOR != m_pWindow && (m_pWindow != window || WINDOWATCURSOR))
        return false;

    PHLLS    foundSurface = nullptr;
    Vector2D surfaceCoords;

    // Check Top Layer
    hitTester.layerSurfaceAt(MOUSE, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_TOP], &surfaceCoords, &foundSurface);
    if (foundSurface)
        return false;

    // Check Overlay Layer
    hitTester.layerSurfaceAt(MOUSE, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY], &surfaceCoords, &foundSurface);
    if (foundSurface)
        return false;

    return true;
}

void CHyprBar::onMouseButton(Event::SCallbackInfo& info, IPointer::SButtonEvent e) {
    if (e.state == WL_POINTER_BUTTON_STATE_PRESSED && inEmbeddedRing()) {
        info.cancelled = true;
        return;
    }
    if (e.state != WL_POINTER_BUTTON_STATE_PRESSED) {
        if (!m_bTouchEv && (m_bCancelledDown || m_bDraggingThis || m_bDragPending))
            handleUpEvent(info);
        return;
    }

    if (inputIsValid())
        handleDownEvent(info, std::nullopt);
}

void CHyprBar::onTouchDown(Event::SCallbackInfo& info, ITouch::SDownEvent e) {
    // Don't do anything if you're already grabbed a window with another finger
    if (!inputIsValid() || e.touchID != 0)
        return;

    handleDownEvent(info, e);
}

void CHyprBar::onTouchUp(Event::SCallbackInfo& info, ITouch::SUpEvent e) {
    // A tap on a button, or a double tap, leaves no drag pending, and its press
    // was taken all the same: left armed, the bar would swallow the release of
    // the next mouse click in the window.
    if (!m_bTouchEv || e.touchID != m_touchId || !(m_bDragPending || m_bCancelledDown || m_bDraggingThis))
        return;

    handleUpEvent(info);
}

void CHyprBar::onMouseMove(Vector2D coords) {
    syncWobble();   // mine: arrasto pelo Super + mouse tambem solta a gelatina
    // mine: na faixa de redimensionar da janela embutida, a seta (o Hyprland mostraria o de redimensionar)
    if (m_embeddedIn.lock()) {
        if (inEmbeddedRing())
            ownCursor("left_ptr");
        else if (m_bCursorSet && g_pGlobalState->cursorOwner == this)
            releaseCursor();
    }
    if (m_hidden || !g_pGlobalState->config.enabled->value())
        return;
    const auto box = assignedBoxGlobal();
    const auto relative = g_pInputManager->getMouseCoordsInternal() - box.pos();
    // ensure proper redraws of button icons on hover when using hardware cursors (mine: e o veu do botao sob o mouse, em todo estilo)
    damageOnButtonHover(relative, box.w);

    // buttons_on_hover: the buttons only exist while the cursor is over the bar,
    // so the whole bar has to be redrawn as the cursor crosses its edge.
    if (g_pGlobalState->config.buttonsOnHover->value()) {
        const bool HOVERED = VECINRECT(relative, 0, 0, box.w, box.h);
        if (HOVERED != m_bBarHovered) {
            m_bBarHovered = HOVERED;
            damageEntire();
        }
    }

    // mine: cursor que indica o que a barra faz: redimensionar na beirada (o do Hyprland so aparece na faixa dele), mao aberta no
    // corpo (arrastar move), mao de clique nos botoes; no arrasto, mao fechada
    if (m_bDraggingThis)
        ownCursor("grabbing");
    else {
        const auto  EDGE = resizeEdge(m_pWindow.lock(), relative, box.w);
        const bool  OVER = inputIsValid();
        const char* NAME = nullptr;
        if (EDGE != Layout::CORNER_NONE && OVER)
            NAME = EDGE == Layout::CORNER_TOPLEFT ? "nw-resize" : EDGE == Layout::CORNER_TOPRIGHT ? "ne-resize" : EDGE == Layout::CORNER_TOP ? "n-resize" :
                EDGE == Layout::CORNER_LEFT                                                                                                 ? "w-resize" :
                                                                                                                                              "e-resize";
        else if (OVER && VECINRECT(relative, 0, 0, box.w, box.h))
            NAME = buttonUnder(relative) ? "pointer" : "grab";
        if (NAME)
            ownCursor(NAME);
        else if (m_bCursorSet && g_pGlobalState->cursorOwner == this)
            releaseCursor();
        else
            m_bCursorSet = false;
    }

    if (!m_bDragPending || m_bTouchEv || !validMapped(m_pWindow) || m_touchId != 0)
        return;

    m_bDragPending = false;
    handleMovement();
}

void CHyprBar::onTouchMove(Event::SCallbackInfo& info, ITouch::SMotionEvent e) {
    if (!m_bDragPending || !m_bTouchEv || !validMapped(m_pWindow) || e.touchID != m_touchId)
        return;

    if (!m_bDraggingThis) {
        // Initial setup for dragging a window.
        (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());
        // Pin it so you can change workspaces while dragging a window
        (void)Config::Actions::pinWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());

        g_layoutManager->beginDragTarget(m_pWindow.lock()->layoutTarget(), MBIND_MOVE);
        m_bDraggingThis = true;
    }
}

void CHyprBar::handleDownEvent(Event::SCallbackInfo& info, std::optional<ITouch::SDownEvent> touchEvent) {
    m_bTouchEv = touchEvent.has_value();
    if (m_bTouchEv)
        m_touchId = touchEvent.value().touchID;

    const auto PWINDOW = m_pWindow.lock();

    auto       COORDS = cursorRelativeToBar();
    if (m_bTouchEv) {
        ITouch::SDownEvent e        = touchEvent.value();
        PHLMONITOR         PMONITOR = nullptr;
        for (auto& m : State::monitorState()->monitors()) {
            if (m->m_name == (!e.device->m_boundOutput.empty() ? e.device->m_boundOutput : "")) {
                PMONITOR = m;
                break;
            }
        }
        PMONITOR = PMONITOR ? PMONITOR : Desktop::focusState()->monitor();
        COORDS   = Vector2D(PMONITOR->m_position.x + e.pos.x * PMONITOR->m_size.x, PMONITOR->m_position.y + e.pos.y * PMONITOR->m_size.y) - assignedBoxGlobal().pos();
    }

    const auto HEIGHT           = g_pGlobalState->config.barHeight->value();
    const auto BARBUTTONPADDING = g_pGlobalState->config.barButtonPadding->value();
    const auto BARPADDING       = g_pGlobalState->config.barPadding->value();
    const auto ALIGNBUTTONS     = g_pGlobalState->config.barButtonsAlignment->value();
    const auto ON_DOUBLE_CLICK  = g_pGlobalState->config.onDoubleClick->value();

    const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";

    // Hyprland measures its border resize band from the window's content, so for
    // a titled window the band sits under the bar and the edge above the bar
    // never resizes. A press in the band above the bar starts that resize here.
    if (!m_bTouchEv && startTopEdgeResize(info, PWINDOW, COORDS))
        return;

    if (!VECINRECT(COORDS, 0, 0, assignedBoxGlobal().w, HEIGHT - 1)) {

        if (m_bDraggingThis) {
            if (m_bTouchEv)
                (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);
            g_layoutManager->endDragTarget();
            LOG(Log::DEBUG, "[minebars] Dragging ended on {:x}", (uintptr_t)PWINDOW.get());
        }

        m_bDraggingThis = false;
        m_bDragPending  = false;
        m_bTouchEv      = false;
        return;
    }

    // don't swallow clicks meant for xdg popups (e.g. context menus) overlapping the bar
    if (PWINDOW->hasPopupAt(COORDS + assignedBoxGlobal().pos()))
        return;

    if (Desktop::focusState()->window() != PWINDOW)
        Desktop::focusState()->fullWindowFocus(PWINDOW, Desktop::FOCUS_REASON_CLICK);

    if (PWINDOW->isFloating())
        Desktop::windowState()->raise(PWINDOW);

    info.cancelled   = true;
    m_bCancelledDown = true;

    if (doButtonPress(BARPADDING, BARBUTTONPADDING, HEIGHT, COORDS, BUTTONSRIGHT))
        return;

    if (!ON_DOUBLE_CLICK.empty() &&
        std::chrono::duration_cast<std::chrono::milliseconds>(Time::steadyNow() - m_lastMouseDown).count() < 400 /* Arbitrary delay I found suitable */) {
        runBarAction(ON_DOUBLE_CLICK);
        m_bDragPending = false;
    } else {
        m_lastMouseDown = Time::steadyNow();
        m_bDragPending  = true;
    }
}

// mine: a barra se comporta como a borda de cima de uma janela comum. A faixa de redimensionar do Hyprland e medida a partir do
// conteudo (sem a barra), e o hyprbars so cobria a faixa acima dela: nas laterais da barra so redimensionava o pedaco que caia na
// faixa do Hyprland. Aqui: acima da barra, as laterais na altura dela e os 4 px de cima, cada um com a borda certa (lateral so a
// largura, cima so a altura, cantos as duas).
Layout::eRectCorner CHyprBar::resizeEdge(PHLWINDOW window, const Vector2D& coords, double WIDTH) {
    static const auto RESIZEONBORDER = CConfigValue<Config::INTEGER>("general:resize_on_border");
    static const auto EXTENDGRAB     = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");

    if (!*RESIZEONBORDER || !window || !window->isFloating() || Fullscreen::controller()->isFullscreen(window))
        return Layout::CORNER_NONE;

    const double     GRAB   = window->presentation().borderSize() + *EXTENDGRAB;
    const double     HEIGHT = g_pGlobalState->config.barHeight->value();
    constexpr double IN = 4, CORNER = 14;   // beirada de cima dentro da barra; tamanho dos cantos
    if (coords.y < -GRAB || coords.y >= HEIGHT || coords.x < -GRAB || coords.x >= WIDTH + GRAB)
        return Layout::CORNER_NONE;

    const bool TOP   = coords.y < IN;
    const bool LEFT  = coords.x < 0 || (TOP && coords.x < CORNER);
    const bool RIGHT = coords.x >= WIDTH || (TOP && coords.x >= WIDTH - CORNER);
    if (!TOP && !LEFT && !RIGHT)
        return Layout::CORNER_NONE;
    return sc<Layout::eRectCorner>((TOP ? Layout::CORNER_TOP : 0) | (LEFT ? Layout::CORNER_LEFT : 0) | (RIGHT ? Layout::CORNER_RIGHT : 0));
}

bool CHyprBar::startTopEdgeResize(Event::SCallbackInfo& info, PHLWINDOW window, const Vector2D& coords) {
    const auto EDGE = resizeEdge(window, coords, assignedBoxGlobal().w);
    if (EDGE == Layout::CORNER_NONE)
        return false;

    if (Desktop::focusState()->window() != window)
        Desktop::focusState()->fullWindowFocus(window, Desktop::FOCUS_REASON_CLICK);
    Desktop::windowState()->raise(window);

    g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_RESIZE, EDGE);
    syncWobble();

    // The press never reaches Hyprland, so neither does the release: the up
    // handler ends the resize the way it ends a titlebar drag.
    info.cancelled   = true;
    m_bCancelledDown = true;
    m_bDraggingThis  = true;
    m_bDragPending   = false;
    return true;
}

void CHyprBar::handleUpEvent(Event::SCallbackInfo& info) {
    // Only the bar that took the press gets here, and its window can have lost
    // focus by the release, as one minimized from its own button has. The
    // release is still this bar's: left armed, it would swallow the release of
    // a later click in the window, and the app would see the button held down.
    if (m_bCancelledDown)
        info.cancelled = true;

    m_bCancelledDown = false;

    if (m_bDraggingThis) {
        g_layoutManager->endDragTarget();
        m_bDraggingThis = false;
        if (m_bTouchEv)
            (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);

        LOG(Log::DEBUG, "[minebars] Dragging ended on {:x}", (uintptr_t)m_pWindow.lock().get());
    }

    m_bDragPending = false;
    m_bTouchEv     = false;
    m_touchId      = 0;
}

void CHyprBar::handleMovement() {
    g_layoutManager->beginDragTarget(m_pWindow.lock()->layoutTarget(), MBIND_MOVE);
    syncWobble();
    m_bDraggingThis = true;
    LOG(Log::DEBUG, "[minebars] Dragging initiated on {:x}", (uintptr_t)m_pWindow.lock().get());
    return;
}

// mine: o clique (e o hover) vale na altura inteira da barra, e o botao da ponta vai ate a beirada da janela, como no
// WinButtons do Arquivos: o circulo tem ~13 px, mas mirar um pouco acima, abaixo ou no canto ainda acerta
static const SHyprButton* buttonAt(Vector2D coords, double width, Config::INTEGER height, Config::INTEGER padding, Config::INTEGER gap, bool right, size_t count) {
    if (coords.y < 0 || coords.y >= height)
        return nullptr;
    float offset = padding;
    for (size_t i = 0; i < count; ++i) {
        const auto& button = g_pGlobalState->buttons[i];
        double x0 = std::floor(right ? width - gap - button.size - offset : offset), x1 = x0 + button.size + gap;
        if (i == 0)
            (right ? x1 : x0) = right ? width : 0;
        if (coords.x >= x0 && coords.x < x1)
            return &button;
        offset += gap + button.size;
    }
    return nullptr;
}

bool CHyprBar::doButtonPress(Config::INTEGER barPadding, Config::INTEGER barButtonPadding, Config::INTEGER barHeight, Vector2D coords, bool right) {
    const auto* button = buttonAt(coords, assignedBoxGlobal().w, barHeight, barPadding, barButtonPadding, right, g_pGlobalState->buttons.size());
    if (button)
        runBarAction(button->cmd);
    return button != nullptr;
}

void CHyprBar::renderBarTitle(const Vector2D& bufferSize, const float scale) {
    const auto COLORVAL         = g_pGlobalState->config.textColor->value();
    const auto SIZE             = g_pGlobalState->config.barTextSize->value();
    const auto WEIGHT           = g_pGlobalState->config.barTextWeight->value();
    const auto FONT             = g_pGlobalState->config.barTextFont->value();
    const auto ALIGN            = g_pGlobalState->config.barTextAlign->value();
    const auto BARPADDING       = g_pGlobalState->config.barPadding->value();
    const auto BARBUTTONPADDING = g_pGlobalState->config.barButtonPadding->value();

    float      buttonSizes = BARBUTTONPADDING;
    for (auto& b : g_pGlobalState->buttons) {
        buttonSizes += b.size + BARBUTTONPADDING;
    }

    const int  scaledSize        = std::round(SIZE * scale);
    const auto scaledButtonsSize = buttonSizes * scale;
    const auto scaledBarPadding  = BARPADDING * scale;
    const int  paddingTotal      = scaledBarPadding * 2 + scaledButtonsSize + (ALIGN != "left" ? scaledButtonsSize : 0);
    const int  maxWidth          = std::clamp(sc<int>(bufferSize.x - paddingTotal), 0, INT_MAX);

    if (m_szLastTitle.empty() || maxWidth < 1) {
        m_pTextTex = nullptr;
        return;
    }

    const CHyprColor COLOR = m_bForcedTitleColor.value_or(configColor(COLORVAL));
    m_pTextTex             = g_pHyprRenderer->renderText(m_szLastTitle, COLOR, scaledSize, false, FONT, maxWidth, WEIGHT.m_value);
}

size_t CHyprBar::getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D& bufferSize, const float scale) {
    float  availableSpace = bufferSize.x - barPadding * scale * 2;
    size_t count          = 0;

    for (const auto& button : g_pGlobalState->buttons) {
        const float buttonSpace = (button.size + barButtonPadding) * scale;
        if (availableSpace >= buttonSpace) {
            count++;
            availableSpace -= buttonSpace;
        } else
            break;
    }

    return count;
}

// O icone ocupa a mesma caixa do disco, inclusive o arredondamento em escala fracionaria.
static CBox buttonBoxAt(const CBox& bar, bool right, int offset, double size) {
    CBox box = {bar.x + (right ? bar.w - offset - size : offset), bar.y + (bar.h - size) / 2, size, size};
    box.round();
    return box;
}

static SP<Render::ITexture> glyphTexture(SHyprButton& button, const CHyprColor& color, float scale, bool mac) {
    const int pixels = std::max(1, static_cast<int>(std::round(button.size * scale)));
    const int mark = mac ? 8 : static_cast<int>(std::round(button.size * 0.62));
    if (button.size <= 0 || mark <= 0)
        return nullptr;

    if (button.iconColor != color) {
        button.glyphTextures.clear();
        button.iconColor = color;
    }
    // Uma textura por tamanho fisico e estilo. Janelas em telas com DPIs distintos compartilham o cache.
    auto& texture = button.glyphTextures[{pixels, mark}];
    if (!texture || !texture->m_texID) {
        auto* surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, pixels, pixels);
        auto* cr = cairo_create(surface);
        cairo_set_source_rgba(cr, color.r, color.g, color.b, color.a);
        WindowGlyph::stroke(cr, button.glyph, pixels, mark * static_cast<double>(pixels) / button.size);
        cairo_destroy(cr);
        if (cairo_surface_status(surface) == CAIRO_STATUS_SUCCESS)
            texture = g_pHyprRenderer->createTexture(surface);
        cairo_surface_destroy(surface);
    }
    return texture;
}

void CHyprBar::renderBarButtons(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a) {
    if (g_pGlobalState->config.buttonsOnHover->value() && !m_bBarHovered)
        return;

    const auto BARBUTTONPADDING = g_pGlobalState->config.barButtonPadding->value();
    const auto BARPADDING       = g_pGlobalState->config.barPadding->value();
    const auto ALIGNBUTTONS     = g_pGlobalState->config.barButtonsAlignment->value();
    const auto INACTIVECOLOR    = g_pGlobalState->config.inactiveButtonColor->value();

    const bool BUTTONSRIGHT    = ALIGNBUTTONS != "left";
    const auto visibleCount    = getVisibleButtonCount(BARBUTTONPADDING, BARPADDING, Vector2D{barBox->w, barBox->h}, scale);

    int        offset = BARPADDING * scale;
    for (size_t i = 0; i < visibleCount; ++i) {
        auto&      button           = g_pGlobalState->buttons[i];
        const auto scaledButtonSize = button.size * scale;
        const auto scaledButtonsPad = BARBUTTONPADDING * scale;

        auto       color = button.bgcol;

        if (INACTIVECOLOR > 0 && !m_bWindowHasFocus)
            color = configColor(INACTIVECOLOR);

        color.a *= a;

        const auto buttonBox = buttonBoxAt(*barBox, BUTTONSRIGHT, offset, scaledButtonSize);
        g_pHyprOpenGL->renderRect(ctx, buttonBox, color, {.round = sc<int>(std::round(scaledButtonSize / 2.0)), .roundingPower = 2.F});
        // mine: veu no botao sob o mouse, como no Arquivos (WinButtons.qml): escuro sobre a barra clara, claro sobre a escura
        if (sc<int>(i) == m_iHoverButton) {
            const auto BC    = m_cRealBarColor->value();
            const bool LIGHT = 0.299 * BC.r + 0.587 * BC.g + 0.114 * BC.b > 0.5;
            CHyprColor veil  = LIGHT ? CHyprColor(0, 0, 0, 0.08) : CHyprColor(1, 1, 1, 0.12);
            veil.a *= a;
            g_pHyprOpenGL->renderRect(ctx, buttonBox, veil, {.round = sc<int>(std::round(scaledButtonSize / 2.0)), .roundingPower = 2.F});
        }

        offset += scaledButtonsPad + scaledButtonSize;
    }
}

void CHyprBar::renderBarButtonsText(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a) {
    if (g_pGlobalState->config.buttonsOnHover->value() && !m_bBarHovered)
        return;

    const auto HEIGHT           = g_pGlobalState->config.barHeight->value();
    const auto BARBUTTONPADDING = g_pGlobalState->config.barButtonPadding->value();
    const auto BARPADDING       = g_pGlobalState->config.barPadding->value();
    const auto ALIGNBUTTONS     = g_pGlobalState->config.barButtonsAlignment->value();
    const auto ICONONHOVER      = g_pGlobalState->config.iconOnHover->value();

    const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";
    const auto visibleCount = getVisibleButtonCount(BARBUTTONPADDING, BARPADDING, Vector2D{barBox->w, barBox->h}, scale);
    if (ICONONHOVER) {
        const auto box = assignedBoxGlobal();
        m_bButtonHovered = buttonAt(g_pInputManager->getMouseCoordsInternal() - box.pos(), box.w, HEIGHT, BARPADDING, BARBUTTONPADDING, BUTTONSRIGHT, visibleCount) != nullptr;
        if (!m_bButtonHovered)
            return;
    }

    const auto& font = g_pGlobalState->config.barTextFont->value();
    int offset = BARPADDING * scale;
    for (size_t i = 0; i < visibleCount; ++i) {
        auto&      button = g_pGlobalState->buttons[i];
        const auto scaledButtonSize = button.size * scale;
        const auto scaledButtonsPad = BARBUTTONPADDING * scale;
        const int  buttonOffset = offset;
        offset += scaledButtonsPad + scaledButtonSize;
        if (button.icon.empty())
            continue;

        const auto fgcol = button.userfg ? button.fgcol : (button.bgcol.r + button.bgcol.g + button.bgcol.b < 1) ? CHyprColor(0xFFFFFFFF) : CHyprColor(0xFF000000);
        if (button.glyph != WindowGlyph::Kind::Text) {
            const auto texture = glyphTexture(button, fgcol, scale, ICONONHOVER);
            if (texture && texture->m_texID)
                g_pHyprOpenGL->renderTexture(ctx, texture, buttonBoxAt(*barBox, BUTTONSRIGHT, buttonOffset, scaledButtonSize), {.a = a});
            continue;
        }
        if (!button.iconTex || button.iconTex->m_texID == 0 || button.iconColor != fgcol || button.iconFont != font || std::abs(button.iconScale - scale) > 1e-6) {
            button.iconTex = g_pHyprRenderer->renderText(button.icon, fgcol, std::round(button.size * 0.62 * scale), false, font, scaledButtonSize);
            button.iconScale = scale;
            button.iconColor = fgcol;
            button.iconFont = font;
        }

        if (!button.iconTex || button.iconTex->m_texID == 0)
            continue;

        const auto iconX = barBox->x + (BUTTONSRIGHT ? barBox->width - buttonOffset - scaledButtonSize / 2.0 : buttonOffset + scaledButtonSize / 2.0) - button.iconTex->m_size.x / 2.0;
        const auto iconY = barBox->y + barBox->height / 2.0 - button.iconTex->m_size.y / 2.0;
        CBox       pos   = {iconX, iconY, button.iconTex->m_size.x, button.iconTex->m_size.y};
        pos.round(); // snap to whole pixels, otherwise the icon is sampled at a half-pixel offset and blurs

        g_pHyprOpenGL->renderTexture(ctx, button.iconTex, pos, {.a = a});
    }
}

void CHyprBar::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) {
    const auto ENABLED = g_pGlobalState->config.enabled->value();

    if (m_bLastEnabledState != ENABLED) {
        m_bLastEnabledState = ENABLED;
        g_pDecorationPositioner->repositionDeco(this);
    }

    // mine: o app pode trocar de modo com a janela aberta (o Brave ao ligar a barra do sistema): confere a cada quadro (barato) e
    // reposiciona fora do desenho, no laco de eventos
    if (const auto W = m_pWindow.lock(); W && !m_bCsdPending && Csd::cheap(W).value_or(m_bCsd) != m_bCsd) {
        m_bCsdPending = true;
        g_pEventLoopManager->doLater([self = m_self] {
            if (const auto BAR = self.lock()) {
                BAR->m_bCsdPending = false;
                BAR->updateRules();
            }
        });
    }

    if (m_hidden || !validMapped(m_pWindow) || !ENABLED)
        return;

    const auto PWINDOW = m_pWindow.lock();

    if (!PWINDOW->m_ruleApplicator->decorate().valueOrDefault())
        return;

    auto data = CBarPassElement::SBarData{this, a};
    Render::IHyprRenderer::addPassElement(ctx, makeUnique<CBarPassElement>(data));
}

// mine: anda a transicao de cor dos botoes (restyle com duration); enquanto dura, pede um quadro novo a todas as barras
static CHyprColor mixColor(const CHyprColor& a, const CHyprColor& b, float t) {
    return CHyprColor(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
}

static void tickStyle() {
    auto& G = *g_pGlobalState;
    if (!G.styling || G.styleSampled)
        return;
    G.styleSampled = true;
    const float MS = std::chrono::duration<float, std::milli>(std::chrono::steady_clock::now() - G.styleStart).count();
    const float T  = G.styleMs > 0 ? std::clamp(MS / G.styleMs, 0.F, 1.F) : 1.F;
    const float E  = 0.5F - 0.5F * std::cos(sc<float>(M_PI) * T);   // entra e sai suave
    for (auto& b : G.buttons) {
        b.bgcol = mixColor(b.fromBg, b.toBg, E);
        if (G.styleFg)
            b.fgcol = mixColor(b.fromFg, b.toFg, E);
    }
    for (auto& bar : G.bars) {
        if (!bar)
            continue;
        bar->damageEntire();
    }
    if (T >= 1.F) {
        G.styling = false;
        G.styleFg = false;
    }
}

void CHyprBar::renderPass(Render::CRenderContext& ctx, PHLMONITOR pMonitor, const float& a) {
    const auto  PWINDOW = m_pWindow.lock();
    tickStyle();
    if (!m_bWobbleHeld)
        syncWobble();   // prende de novo quando a janela assentou

    static auto PENABLEBLURGLOBAL = CConfigValue<Config::BOOL>("decoration:blur:enabled");
    const auto  BARCOLOR          = g_pGlobalState->config.barColor->value();
    const auto  HEIGHT            = g_pGlobalState->config.barHeight->value();
    const auto  PRECEDENCE        = g_pGlobalState->config.barPrecedenceOverBorder->value();
    const auto  ALIGNBUTTONS      = g_pGlobalState->config.barButtonsAlignment->value();
    const auto  ENABLETITLE       = g_pGlobalState->config.barTitleEnabled->value();
    const auto  ENABLEBLUR        = g_pGlobalState->config.barBlur->value();
    const auto  INACTIVECOLOR     = g_pGlobalState->config.inactiveButtonColor->value();

    if (INACTIVECOLOR > 0)
        m_bWindowHasFocus = PWINDOW == Desktop::focusState()->window();

    const CHyprColor DEST_COLOR = m_bForcedBarColor.value_or(configColor(BARCOLOR));
    if (DEST_COLOR != m_cRealBarColor->goal())
        *m_cRealBarColor = DEST_COLOR;

    CHyprColor color = m_cRealBarColor->value();

    color.a *= a;
    const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";
    // mine: deformada, o desfoque e a cor sao desenhados mais abaixo (ramo TRANSFORMED), como textura. O mesmo vale para um
    // quadro sem mascara (stencil): a foto da janela que o Hyprland anima ao fechar nao tem, e a sobra de 3x o raio saia inteira
    const bool NOSTENCIL    = !ctx.m_data.currentFB || !ctx.m_data.currentFB->getStencilTex();
    const bool TRANSFORMED  = PWINDOW->effects().hasActiveTransformers() || NOSTENCIL;
    // mine: com o vidro por baixo, o desfoque da barra cobriria o vidro (como o no_blur na janela)
    const bool GLASS        = Glass::wanted(PWINDOW);
    const bool SHOULDBLUR   = ENABLEBLUR && *PENABLEBLURGLOBAL && color.a < 1.F && !TRANSFORMED && !GLASS;

    if (HEIGHT < 1) {
        m_iLastHeight = HEIGHT;
        return;
    }

    const auto PWORKSPACE      = PWINDOW->m_workspace;
    const auto WORKSPACEOFFSET = PWORKSPACE && !(PWINDOW->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();

    const auto ROUNDING = PWINDOW->presentation().rounding() + (PRECEDENCE ? 0 : PWINDOW->presentation().borderSize());

    const auto scaledRounding = ROUNDING > 0 ? ROUNDING * pMonitor->m_scale - 2 /* idk why but otherwise it looks bad due to the gaps */ : 0;

    const auto DECOBOX = assignedBoxGlobal();

    const auto BARBUF = DECOBOX.size() * pMonitor->m_scale;

    CBox       titleBarBox = {DECOBOX.x - pMonitor->m_position.x, DECOBOX.y - pMonitor->m_position.y, DECOBOX.w,
                              DECOBOX.h + ROUNDING * 3 /* to fill the bottom cuz we can't disable rounding there */};

    titleBarBox.translate(PWINDOW->presentation().floatingOffset()).scale(pMonitor->m_scale).round();
    const CBox exactBarBox = CBox{DECOBOX.x - pMonitor->m_position.x, DECOBOX.y - pMonitor->m_position.y, DECOBOX.w, DECOBOX.h}
                                 .translate(PWINDOW->presentation().floatingOffset())
                                 .scale(pMonitor->m_scale)
                                 .round();

    if (titleBarBox.w < 1 || titleBarBox.h < 1)
        return;

    // mine: deformada (gelatina, animacao de tamanho), a janela e desenhada num quadro a parte, transladado. Ali o corte
    // (scissor) e a mascara (stencil) usam coordenadas da tela e nao valem (a sobra de 3x o raio aparecia como um retangulo
    // escuro), e o desfoque do renderRect zera a translacao (saia no lugar errado: o retangulo no terminal transparente). Entao,
    // deformada: o desfoque ao vivo do que esta atras da janela (o Hyprland guarda uma copia limpa do fundo; as outras janelas
    // entram) desenhado como textura, que respeita a translacao, por cima da sombra como no desenho normal, e a cor; os dois
    // cortados na barra pela area de desenho (cantos de cima arredondados, base reta). Sem a copia, o desfoque do wallpaper
    if (TRANSFORMED) {
        CBox tall = exactBarBox;
        tall.h += std::round(scaledRounding * 3);
        CBox clipBox = exactBarBox;
        ctx.m_data.renderModif.applyToBox(clipBox);
        // mais dois quadradinhos do tamanho do raio logo abaixo das pontas: preenchem os cantos arredondados de cima do conteudo
        // (a juncao com a barra), como a sobra faz no desenho normal; a parte dentro do arco fica por baixo do conteudo
        const double R = std::ceil(scaledRounding) + 1;
        CRegion      clip{clipBox};
        if (R > 1) {
            clip.add(CBox{clipBox.x, clipBox.y + clipBox.h, R, R});
            clip.add(CBox{clipBox.x + clipBox.w - R, clipBox.y + clipBox.h, R, R});
        }
        SP<Render::ITexture> bg;
        if (ENABLEBLUR && *PENABLEBLURGLOBAL && color.a < 1.F && !GLASS) {
            if (!ctx.m_backdropCaptures.empty() && ctx.m_backdropCaptures.back().framebuffer) {
                CFramebufferBindingGuard bindings{g_pHyprRenderer->glBackend()};
                auto                     state = ctx.saveDrawState();
                // o desfoque trabalha em buffers do tamanho da tela: projecao e translacao da tela, nao as do quadro (com as do
                // quadro so um pedaco do tamanho da janela era desfocado e o resto da barra pegava lixo)
                ctx.m_data.renderModif = {};
                ctx.m_data.fbSize      = pMonitor->m_transformedSize;
                g_pHyprRenderer->setProjectionType(ctx, Render::RPT_MONITOR);
                const auto FB = g_pHyprRenderer->blurMainFramebuffer(ctx, a, CRegion{tall});
                if (FB)
                    bg = FB->getTexture();
            }
            if (!bg)
                bg = g_pHyprRenderer->getBlurTexture(ctx);
        }
        if (bg && bg->m_size.x > 0 && bg->m_size.y > 0) {
            const auto UV = resolveBlurUV(tall, bg->m_size);
            g_pHyprOpenGL->renderTexture(ctx, bg, tall,
                                         CHyprOpenGLImpl::STextureRenderData{
                                             .damage                      = &clip,
                                             .a                           = 1.F,
                                             .round                       = sc<int>(scaledRounding),
                                             .roundingPower               = m_pWindow->presentation().roundingPower(),
                                             .allowCustomUV               = true,
                                             .allowDim                    = false,
                                             .primarySurfaceUVTopLeft     = UV.pos(),
                                             .primarySurfaceUVBottomRight = UV.pos() + UV.size(),
                                         });
        }
        // sem o desfoque para apagar a cor depois (abaixo), a cor fica so na barra
        CRegion colorClip = bg ? clip : CRegion{clipBox};
        g_pHyprOpenGL->renderRect(ctx, tall, color,
                                  CHyprOpenGLImpl::SRectRenderData{.damage = &colorClip, .round = sc<int>(scaledRounding), .roundingPower = m_pWindow->presentation().roundingPower()});
        // dentro do arco do canto (por baixo do conteudo) fica so o desfoque, como no desenho normal (la a mascara tira a cor): numa
        // janela semitransparente a cor da barra aparecia ali como um bloco escuro. O desfoque de novo, no formato exato do conteudo
        // (a caixa e o raio da janela): com 1 px para dentro e o raio menor, como a mascara do desenho normal, sobrava um arco fino
        // da cor sob a borda do conteudo. Com o mesmo formato, a borda suavizada dos dois coincide
        if (bg && R > 1) {
            CRegion corners{CBox{clipBox.x, clipBox.y + clipBox.h, R, R}};
            corners.add(CBox{clipBox.x + clipBox.w - R, clipBox.y + clipBox.h, R, R});
            const CBox content{exactBarBox.x, exactBarBox.y + exactBarBox.h, exactBarBox.w, R * 3};
            const auto UVC = resolveBlurUV(content, bg->m_size);
            g_pHyprOpenGL->renderTexture(ctx, bg, content,
                                         CHyprOpenGLImpl::STextureRenderData{
                                             .damage                      = &corners,
                                             .a                           = 1.F,
                                             .round                       = sc<int>(std::round(PWINDOW->presentation().rounding() * pMonitor->m_scale)),
                                             .roundingPower               = m_pWindow->presentation().roundingPower(),
                                             .allowCustomUV               = true,
                                             .allowDim                    = false,
                                             .primarySurfaceUVTopLeft     = UVC.pos(),
                                             .primarySurfaceUVBottomRight = UVC.pos() + UVC.size(),
                                         });
        }
    } else {
        // mine: o renderRect com desfoque usa uma mascara propria (apaga a nossa) e pinta a cor por cima sem mascara: a cor da sobra
        // de 3x o raio ia para baixo da janela e aparecia enquanto ela esmaece ao abrir (faixa escura sob a barra). Entao o desfoque
        // vem antes e so na barra e nas juncoes (os quadradinhos do raio sob as pontas), e a cor depois, com a nossa mascara
        if (SHOULDBLUR) {
            const double R = std::ceil(scaledRounding) + 1;
            CRegion      clip{exactBarBox};
            if (R > 1) {
                clip.add(CBox{exactBarBox.x, exactBarBox.y + exactBarBox.h, R, R});
                clip.add(CBox{exactBarBox.x + exactBarBox.w - R, exactBarBox.y + exactBarBox.h, R, R});
            }
            g_pHyprOpenGL->renderRect(ctx, titleBarBox, CHyprColor(color.r, color.g, color.b, 0.F),
                                      CHyprOpenGLImpl::SRectRenderData{.damage        = &clip,
                                                                       .round         = sc<int>(scaledRounding),
                                                                       .roundingPower = m_pWindow->presentation().roundingPower(),
                                                                       .blur          = true,
                                                                       .blurA         = a});
        }

        g_pHyprOpenGL->scissor(ctx, titleBarBox);

        if (ROUNDING) {
            // the +1 is a shit garbage temp fix until renderRect supports an alpha matte
            // mine: com o vidro nao ha desfoque da janela cobrindo essa sobra de 1 px: a cor da barra aparecia como uma linha escura no
            // topo do conteudo. Ali o recorte e o formato exato do conteudo (a caixa e o raio da janela)
            const double INSET     = GLASS ? 0 : 1;
            CBox         windowBox = {PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT).x + PWINDOW->presentation().floatingOffset().x - pMonitor->m_position.x + INSET,
                                      PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT).y + PWINDOW->presentation().floatingOffset().y - pMonitor->m_position.y + INSET,
                                      PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT).x - 2 * INSET, PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT).y - 2 * INSET};

            if (windowBox.w < 1 || windowBox.h < 1)
                return;

            // the stencil write mask may have been left at 0 by an earlier pass (e.g. blur),
            // which would make both the clear and the window cutout below silently do nothing
            glStencilMask(0xFF);
            glClearStencil(0);
            glClear(GL_STENCIL_BUFFER_BIT);

            g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, true);

            glStencilFunc(GL_ALWAYS, 1, -1);
            glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);

            glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_FALSE);

            windowBox.translate(WORKSPACEOFFSET).scale(pMonitor->m_scale).round();
            const int CUTROUND = GLASS ? sc<int>(std::round(PWINDOW->presentation().rounding() * pMonitor->m_scale)) : sc<int>(scaledRounding);
            g_pHyprOpenGL->renderRect(ctx, windowBox, CHyprColor(0, 0, 0, 0),
                                      CHyprOpenGLImpl::SRectRenderData{.round = CUTROUND, .roundingPower = m_pWindow->presentation().roundingPower()});
            glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);

            glStencilFunc(GL_NOTEQUAL, 1, -1);
            glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);
        }

        g_pHyprOpenGL->renderRect(ctx, titleBarBox, color,
                                  CHyprOpenGLImpl::SRectRenderData{.round = sc<int>(scaledRounding), .roundingPower = m_pWindow->presentation().roundingPower()});
    }

    // render title
    if (ENABLETITLE) {
        const int scaledSize = std::round(g_pGlobalState->config.barTextSize->value() * pMonitor->m_scale);
        const auto& title = m_forcedTitle ? *m_forcedTitle : PWINDOW->metadata().title();
        if (m_szLastTitle != title || m_bWindowSizeChanged || !m_pTextTex || m_pTextTex->m_texID == 0 || m_bTitleColorChanged || m_iLastScaledTextSize != scaledSize) {
            m_szLastTitle = title;
            renderBarTitle(BARBUF, pMonitor->m_scale);
            m_iLastScaledTextSize = scaledSize;
        }
    }

    if (ROUNDING) {
        // cleanup stencil
        glClearStencil(0);
        glClear(GL_STENCIL_BUFFER_BIT);
        g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
        glStencilMask(-1);
        glStencilFunc(GL_ALWAYS, 1, 0xFF);
    }

    CBox textBox = {titleBarBox.x, titleBarBox.y, BARBUF.x, BARBUF.y};
    if (ENABLETITLE && m_pTextTex) {
        const auto BARPADDING       = g_pGlobalState->config.barPadding->value();
        const auto BARBUTTONPADDING = g_pGlobalState->config.barButtonPadding->value();
        const auto ALIGN            = g_pGlobalState->config.barTextAlign->value();

        float      buttonSizes = BARBUTTONPADDING;
        for (auto& b : g_pGlobalState->buttons) {
            buttonSizes += b.size + BARBUTTONPADDING;
        }

        const auto scaledBorderSize  = PWINDOW->presentation().borderSize() * pMonitor->m_scale;
        const auto scaledButtonsSize = buttonSizes * pMonitor->m_scale;
        const auto scaledBarPadding  = BARPADDING * pMonitor->m_scale;
        const auto xOffset           = ALIGN == "left" ? std::round(scaledBarPadding + (BUTTONSRIGHT ? 0 : scaledButtonsSize)) :
                                                         std::round(((BARBUF.x - scaledBorderSize) / 2.0 - m_pTextTex->m_size.x / 2.0));
        const auto yOffset           = std::round((BARBUF.y - m_pTextTex->m_size.y) / 2.0);
        CBox       titleBox          = {textBox.x + xOffset, textBox.y + yOffset, m_pTextTex->m_size.x, m_pTextTex->m_size.y};

        g_pHyprOpenGL->renderTexture(ctx, m_pTextTex, titleBox, {.a = a});
    }

    renderBarButtons(ctx, &textBox, pMonitor->m_scale, a);

    g_pHyprOpenGL->scissor(ctx, nullptr);

    renderBarButtonsText(ctx, &textBox, pMonitor->m_scale, a);

    m_bWindowSizeChanged = false;
    m_bTitleColorChanged = false;

    // dynamic updates change the extents
    if (m_iLastHeight != HEIGHT) {
        PWINDOW->layoutTarget()->recalc();
        m_iLastHeight = HEIGHT;
    }
}

eDecorationType CHyprBar::getDecorationType() {
    return DECORATION_CUSTOM;
}

// mine: gelatina so quando o usuario arrasta ou redimensiona a janela. A do Hyprland balanca a cada mudanca de posicao (abrir,
// centralizar, o layout reorganizar); aqui a propriedade no_wobble fica ligada (prioridade mais baixa: uma regra do usuario vence)
// e solta enquanto esta janela e o alvo do arrasto. Depois de soltar, so prende de novo quando ela terminou de balancar (prender
// no meio cortaria o balanco)
void CHyprBar::syncWobble() {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW)
        return;
    const auto& DRAG   = g_layoutManager->dragController();
    const bool  MOVING = DRAG && DRAG->target() && DRAG->target() == PWINDOW->layoutTarget() && (DRAG->mode() == MBIND_MOVE || DRAG->mode() == MBIND_RESIZE);
    // mine: janela embutida (o jogo no painel do Godot) e o pai dela ficam sem gelatina: a filha e outra janela, movida pelo app
    // atras do pai e com atraso; o pai entortaria e ela seguiria reta
    const bool EMBED = m_embeddedIn.lock() || std::ranges::any_of(g_pGlobalState->bars, [&](const auto& b) { const auto B = b.lock(); return B && B->m_embeddedIn.lock() == PWINDOW; });
    if (MOVING && m_bWobbleHeld && !EMBED) {
        PWINDOW->m_ruleApplicator->noWobble().unset(Desktop::Types::PRIORITY_LAYOUT);
        m_bWobbleHeld = false;
    } else if (!MOVING && !m_bWobbleHeld && !PWINDOW->effects().hasActiveTransformers()) {
        PWINDOW->m_ruleApplicator->noWobble().set(true, Desktop::Types::PRIORITY_LAYOUT);
        m_bWobbleHeld = true;
    }
}

void CHyprBar::runBarAction(const std::string& command) {
    if (command == "hyprctl eval 'hl.plugin.minebars.maximize()'")
        toggleMaximized();   // usa a janela clicada mesmo que o foco mude
    else
        Config::Supplementary::executor()->spawn(command);
}

void CHyprBar::toggleMaximized() {
    setMaximized(!m_restoreBox.has_value());
}

void CHyprBar::setMaximized(bool maximize) {
    const auto win = m_pWindow.lock();
    if (!validMapped(win) || m_settingMax || maximize == m_restoreBox.has_value())
        return;
    const auto target = win->layoutTarget();
    if (!target || !target->space() || Fullscreen::controller()->getFullscreenModes(win).internal == Fullscreen::FSMODE_FULLSCREEN)
        return;

    m_settingMax = true;
    if (maximize) {
        if (Fullscreen::controller()->getFullscreenModes(win).internal == Fullscreen::FSMODE_MAXIMIZED)
            Fullscreen::controller()->setFullscreenMode(win, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE);
        if (!win->isFloating())
            (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, win);
        const auto floating = win->layoutTarget();
        if (win->isFloating() && floating && floating->space()) {
            m_restoreBox = floating->position().copy().translate(-floating->space()->workArea().pos());
            m_maxArea = {};
            fitMaximized();
            Fullscreen::controller()->setFullscreenMode(win, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_MAXIMIZED, std::nullopt, Fullscreen::FULLSCREEN_MUTATION_TRANSFER);
        }
    } else {
        const auto box = m_restoreBox->copy().translate(target->space()->workArea().pos());
        m_restoreBox.reset();
        Fullscreen::controller()->setFullscreenMode(win, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE, std::nullopt, Fullscreen::FULLSCREEN_MUTATION_TRANSFER);
        if (win->isFloating())
            g_layoutManager->setTargetGeom(box, target);
    }
    m_settingMax = false;
}

void CHyprBar::fitMaximized() {
    const auto win = m_pWindow.lock();
    if (!m_restoreBox || !validMapped(win) || !win->isFloating())
        return;
    const auto target = win->layoutTarget();
    if (!target || !target->space() || Fullscreen::controller()->getFullscreenModes(win).internal != Fullscreen::FSMODE_NONE)
        return;
    const auto area = target->space()->workArea();
    const auto ext = win->getFullWindowReservedArea();
    const CBox content{area.pos() + ext.topLeft, area.size() - ext.topLeft - ext.bottomRight};
    if (content.empty() || content == m_maxArea)
        return;
    m_maxArea = content;   // setTargetGeom tambem atualiza as decoracoes
    g_layoutManager->setTargetGeom(content, target);
}

void CHyprBar::updateWindow(PHLWINDOW pWindow) {
    if (m_restoreBox && !m_settingMax)
        fitMaximized();
    syncWobble();
    damageEntire();
}

void CHyprBar::clearHover() {
    if (g_pGlobalState->cursorOwner == this)
        releaseCursor();
    m_bCursorSet = m_bButtonHovered = m_bBarHovered = false;
    m_iHoverButton = -1;
}

// mine: o cursor da barra (redimensionar, mao aberta para arrastar, mao fechada no arrasto, mao de clique nos botoes). Um nome so
// pela setCursorFromName o Hyprland trocava de volta para a seta ao processar o mesmo movimento; com a trava de cursor sobrescrito
// ele deixa o nosso ate a barra devolver. So a barra dona devolve, para a de uma janela vizinha nao apagar o dela
void CHyprBar::ownCursor(const char* name) {
    if (m_cursorName != name) {
        g_pHyprRenderer->setCursorFromName(name, true);
        m_cursorName = name;
    }
    g_pInputManager->m_cursorImageOverridden = true;
    g_pGlobalState->cursorOwner              = this;
    m_bCursorSet                             = true;
}

void CHyprBar::releaseCursor() {
    g_pGlobalState->cursorOwner              = nullptr;
    g_pInputManager->m_cursorImageOverridden = false;
    g_pHyprRenderer->setCursorFromName("left_ptr", true);
    m_cursorName.clear();
    m_bCursorSet = false;
}

// mine: com a barra ligada, o maximizar nativo fica bloqueado nesta janela e o pedido do app vai pelo stateRequest. So devolve o
// bloqueio que nos mesmos pusemos (um suppress_event "maximize" do usuario fica como esta)
void CHyprBar::syncMaximize() {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW)
        return;
    auto&      policy = PWINDOW->fullscreenPolicy();
    auto       sup    = policy.requestSuppression();
    const bool WANT   = g_pGlobalState->config.enabled->value();
    if (WANT && !sup.maximize) {
        sup.maximize = true;
        policy.setRequestSuppression(sup);
        m_bMaxHeld = true;
    } else if (!WANT && m_bMaxHeld) {
        sup.maximize = false;
        policy.setRequestSuppression(sup);
        m_bMaxHeld = false;
    }
}

void CHyprBar::onConfigReloaded() {
    if (!g_pGlobalState->config.enabled->value() && m_restoreBox)
        setMaximized(false);
    syncMaximize();
    if (!g_pGlobalState->config.enabled->value())
        clearHover();
    m_bTitleColorChanged = true;
    m_pTextTex           = nullptr;

    g_pDecorationPositioner->repositionDeco(this);
    damageEntire();
}

void CHyprBar::damageEntire() {
    if (!m_hidden && g_pGlobalState->config.enabled->value())
        g_pHyprRenderer->damageBox(assignedBoxGlobal());
}

Vector2D CHyprBar::cursorRelativeToBar() {
    return g_pInputManager->getMouseCoordsInternal() - assignedBoxGlobal().pos();
}

eDecorationLayer CHyprBar::getDecorationLayer() {
    return DECORATION_LAYER_UNDER;
}

uint64_t CHyprBar::getDecorationFlags() {
    if (m_hidden || !g_pGlobalState->config.enabled->value())
        return 0;
    return DECORATION_ALLOWS_MOUSE_INPUT | (g_pGlobalState->config.barPartOfWindow->value() ? DECORATION_PART_OF_MAIN_WINDOW : 0);
}

CBox CHyprBar::assignedBoxGlobal() {
    if (!validMapped(m_pWindow))
        return {};

    CBox box = m_bAssignedBox;
    box.translate(g_pDecorationPositioner->getEdgeDefinedPoint(DECORATION_EDGE_TOP, m_pWindow.lock()));

    const auto PWORKSPACE      = m_pWindow->m_workspace;
    const auto WORKSPACEOFFSET = PWORKSPACE && !(m_pWindow->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();

    return box.translate(WORKSPACEOFFSET);
}

PHLWINDOW CHyprBar::getOwner() {
    return m_pWindow.lock();
}

void CHyprBar::setTitle(std::optional<std::string> title) {
    m_forcedTitle = std::move(title);
    damageEntire();
}

void CHyprBar::updateRules() {
    const auto PWINDOW              = m_pWindow.lock();
    auto       prevHidden           = m_hidden;
    auto       prevForcedTitleColor = m_bForcedTitleColor;

    m_bForcedBarColor   = std::nullopt;
    m_bForcedTitleColor = std::nullopt;
    m_hidden            = false;

    const auto& props = PWINDOW->m_ruleApplicator->m_otherProps.props;
    if (const auto rule = props.find(g_pGlobalState->nobarRuleIdx); rule != props.end()) {
        const auto& value = rule->second->effect;
        const auto traits = PWINDOW->backend().traits();
        m_hidden = value == "main" ? !traits.modal && !traits.transient && !PWINDOW->backend().parent() : truthy(value);
    }
    // mine: o app desenha os proprios botoes (pediu "client side" ao compositor): a barra sobraria duplicada
    if (g_pGlobalState->config.detectCsd->value() && g_pGlobalState->config.enabled->value())
        Csd::honor(PWINDOW);
    m_bCsd = Csd::drawsOwn(PWINDOW);
    if (m_bCsd && g_pGlobalState->config.detectCsd->value())
        m_hidden = true;
    syncEmbedded(PWINDOW);
    if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pGlobalState->barColorRuleIdx))
        m_bForcedBarColor = CHyprColor(Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pGlobalState->barColorRuleIdx)->effect).value_or(0));
    if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pGlobalState->titleColorRuleIdx))
        m_bForcedTitleColor = CHyprColor(Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pGlobalState->titleColorRuleIdx)->effect).value_or(0));

    if (prevHidden != m_hidden) {
        g_pHyprRenderer->damageBox(assignedBoxGlobal());
        clearHover();
        g_pDecorationPositioner->repositionDeco(this);
    }
    if (prevForcedTitleColor != m_bForcedTitleColor)
        m_bTitleColorChanged = true;
    syncMaximize();   // as regras podem ter refeito o bloqueio de eventos da janela
}

// mine: janela embutida (X11 transitoria e sem moldura, como o jogo dentro do painel do Godot): parte do pai, entao sem borda, sombra,
// animacao de abrir e gelatina, e sem redimensionar pela beirada
void CHyprBar::syncEmbedded(PHLWINDOW window) {
    const auto PARENT = Csd::embeddedParent(window);
    m_embeddedIn      = PARENT;
    const bool WANT   = !!PARENT;
    if (WANT == m_bEmbedHeld)
        return;
    auto& rules = window->m_ruleApplicator;
    if (WANT) {
        rules->borderSize().set(0, Desktop::Types::PRIORITY_LAYOUT);
        rules->noShadow().set(true, Desktop::Types::PRIORITY_LAYOUT);
        rules->noAnim().set(true, Desktop::Types::PRIORITY_LAYOUT);
    } else {
        rules->borderSize().unset(Desktop::Types::PRIORITY_LAYOUT);
        rules->noShadow().unset(Desktop::Types::PRIORITY_LAYOUT);
        rules->noAnim().unset(Desktop::Types::PRIORITY_LAYOUT);
    }
    m_bEmbedHeld = WANT;
    g_pDecorationPositioner->forceRecalcFor(window);
    window->presentation().updateDecorations();
    g_pHyprRenderer->damageWindow(window);
}

// a faixa em volta da janela embutida onde o Hyprland comecaria a redimensionar (borda + area extra de agarrar)
bool CHyprBar::inEmbeddedRing() {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW || !m_embeddedIn.lock() || !validMapped(PWINDOW))
        return false;
    static const auto EXTENDGRAB = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
    const auto        POS        = PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    const auto        SIZE       = PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    const CBox        BOX        = {POS.x, POS.y, SIZE.x, SIZE.y};
    const auto        MOUSE      = g_pInputManager->getMouseCoordsInternal();
    if (!BOX.copy().expand(*EXTENDGRAB + PWINDOW->presentation().borderSize()).containsPoint(MOUSE) || BOX.containsPoint(MOUSE))
        return false;
    // so se o Hyprland pegaria esta janela ali (um menu do app aberto por cima da faixa recebe o clique normalmente)
    Desktop::CViewHitTester hitTester{*Desktop::viewState()};
    return hitTester.windowAt(MOUSE, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING) == PWINDOW;
}

bool CHyprBar::buttonUnder(Vector2D coords) {
    const auto padding = g_pGlobalState->config.barPadding->value();
    const auto gap     = g_pGlobalState->config.barButtonPadding->value();
    const auto height  = g_pGlobalState->config.barHeight->value();
    const auto width   = assignedBoxGlobal().w;
    const bool right   = g_pGlobalState->config.barButtonsAlignment->value() != "left";
    const auto count   = getVisibleButtonCount(gap, padding, {width, static_cast<double>(height)}, 1.F);
    return buttonAt(coords, width, height, padding, gap, right, count) != nullptr;
}

void CHyprBar::damageOnButtonHover(Vector2D coords, double width) {
    const auto padding = g_pGlobalState->config.barPadding->value();
    const auto gap = g_pGlobalState->config.barButtonPadding->value();
    const auto height = g_pGlobalState->config.barHeight->value();
    const bool right = g_pGlobalState->config.barButtonsAlignment->value() != "left";
    const auto count = getVisibleButtonCount(gap, padding, {width, static_cast<double>(height)}, 1.F);
    const auto* button = buttonAt(coords, width, height, padding, gap, right, count);
    const int   index  = button ? sc<int>(button - g_pGlobalState->buttons.data()) : -1;
    if (index != m_iHoverButton) {
        m_iHoverButton   = index;
        m_bButtonHovered = button != nullptr;
        damageEntire();
    }
}
