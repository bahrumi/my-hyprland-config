#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/gl/GLTexture.hpp>
#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRule.hpp>
#include <hyprland/src/helpers/AnimatedVariable.hpp>
#include <hyprland/src/helpers/time/Time.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include "globals.hpp"

#define private public
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#undef private

namespace Event {
    struct SCallbackInfo;
}

class CHyprBar : public IHyprWindowDecoration {
  public:
    CHyprBar(PHLWINDOW);
    virtual ~CHyprBar();

    virtual SDecorationPositioningInfo getPositioningInfo();

    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);

    virtual void                       draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation);

    virtual eDecorationType            getDecorationType();

    virtual void                       updateWindow(PHLWINDOW);

    virtual void                       damageEntire();

    virtual eDecorationLayer           getDecorationLayer();

    virtual uint64_t                   getDecorationFlags();

    virtual std::string                getDisplayName();

    PHLWINDOW                          getOwner();

    void                               toggleMaximized();
    void                               updateRules();
    void                               setTitle(std::optional<std::string> title);
    void                               onConfigReloaded();

    WP<CHyprBar>                       m_self;

  private:
    PHLWINDOWREF               m_pWindow;

    CBox                       m_bAssignedBox;

    SP<Render::ITexture>       m_pTextTex;

    bool                       m_bWindowSizeChanged = false;
    bool                       m_hidden             = false;
    bool                       m_bTitleColorChanged = false;
    bool                       m_bButtonHovered     = false;
    int                        m_iHoverButton       = -1;   // mine: botao sob o mouse (o veu do hover, como no Arquivos)
    bool                       m_bBarHovered        = false;
    bool                       m_bCursorSet         = false;   // mine: esta barra pos o cursor de redimensionar
    std::string                m_cursorName;                   // o cursor que ela pos
    bool                       m_bWobbleHeld        = false;   // mine: gelatina presa (no_wobble) fora do arrasto do usuario
    bool                       m_bMaxHeld           = false;   // mine: maximizar nativo bloqueado por nos (syncMaximize)
    bool                       m_bCsd               = false;   // mine: a janela desenha os proprios botoes (csd.cpp)
    bool                       m_bCsdPending        = false;
    PHLWINDOWREF               m_embeddedIn;                   // mine: a janela-mae, quando esta e embutida (o jogo no painel do Godot)
    bool                       m_bEmbedHeld         = false;
    std::optional<CBox>         m_restoreBox;      // relativa a area util, por janela
    CBox                        m_maxArea;
    bool                        m_settingMax = false;
    std::chrono::steady_clock::time_point m_lastMaxRequest;   // pedidos do app repetidos em seguida contam uma vez
    std::chrono::steady_clock::time_point m_created = std::chrono::steady_clock::now();   // quando a janela ganhou a barra
    void                        setMaximized(bool maximize);
    void                        fitMaximized();
    void                        runBarAction(const std::string& command);
    bool                       m_bLastEnabledState  = false;
    bool                       m_bWindowHasFocus    = false;
    std::optional<CHyprColor>  m_bForcedBarColor;
    std::optional<CHyprColor>  m_bForcedTitleColor;
    std::optional<std::string> m_forcedTitle;

    Time::steady_tp            m_lastMouseDown = Time::steadyNow();

    PHLANIMVAR<CHyprColor>     m_cRealBarColor;

    Vector2D                   cursorRelativeToBar();

    void                       renderPass(Render::CRenderContext& ctx, PHLMONITOR, float const& a);
    void                       renderBarTitle(const Vector2D& bufferSize, const float scale);
    void renderBarButtons(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a);
    void renderBarButtonsText(Render::CRenderContext& ctx, CBox* barBox, const float scale, const float a);
    void clearHover();
    void ownCursor(const char* name);
    void releaseCursor();
    bool buttonUnder(Vector2D coords);
    void syncEmbedded(PHLWINDOW window);
    bool inEmbeddedRing();
    void damageOnButtonHover(Vector2D coords, double width);

    bool inputIsValid();
    void onMouseButton(Event::SCallbackInfo& info, IPointer::SButtonEvent e);
    void onTouchDown(Event::SCallbackInfo& info, ITouch::SDownEvent e);
    void onTouchUp(Event::SCallbackInfo& info, ITouch::SUpEvent e);
    void onMouseMove(Vector2D coords);
    void onTouchMove(Event::SCallbackInfo& info, ITouch::SMotionEvent e);

    void handleDownEvent(Event::SCallbackInfo& info, std::optional<ITouch::SDownEvent> touchEvent);
    void handleUpEvent(Event::SCallbackInfo& info);
    bool startTopEdgeResize(Event::SCallbackInfo& info, PHLWINDOW window, const Vector2D& coords);
    Layout::eRectCorner resizeEdge(PHLWINDOW window, const Vector2D& coords, double width);
    void                syncWobble();
    void                syncMaximize();
    void handleMovement();
    bool doButtonPress(Config::INTEGER barPadding, Config::INTEGER barButtonPadding, Config::INTEGER barHeight, Vector2D COORDS, bool BUTTONSRIGHT);

    CBox assignedBoxGlobal();

    CHyprSignalListener m_clientStateRequest;
    CHyprSignalListener m_clientTraitsChanged;
    CHyprSignalListener m_pMouseButtonCallback;
    CHyprSignalListener m_pTouchDownCallback;
    CHyprSignalListener m_pTouchUpCallback;

    CHyprSignalListener m_pTouchMoveCallback;
    CHyprSignalListener m_pMouseMoveCallback;

    std::string         m_szLastTitle;
    int                 m_iLastScaledTextSize = 0;

    bool                m_bDraggingThis  = false;
    bool                m_bTouchEv       = false;
    bool                m_bDragPending   = false;
    bool                m_bCancelledDown = false;
    int                 m_touchId        = 0;

    // for dynamic updates
    int    m_iLastHeight = 0;

    size_t getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D& bufferSize, const float scale);

    friend class CBarPassElement;
};
