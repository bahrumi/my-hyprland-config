#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <GLES3/gl32.h>
#include "globals.hpp"

// mine: a foto que o Hyprland anima ao fechar a janela tem so o conteudo, sem o fundo desfocado: durante o fechamento o que esta atras
// aparecia nitido atraves da janela (e a barra ficava escura). Esta decoracao, por cima de tudo da janela, copia a cada quadro normal o
// retangulo final da janela na tela (fundo desfocado, conteudo e barra) e, so na foto do fechamento, desenha a copia por cima
class CMineLook : public IHyprWindowDecoration {
  public:
    CMineLook(PHLWINDOW);
    virtual ~CMineLook() = default;

    virtual SDecorationPositioningInfo getPositioningInfo();
    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);
    virtual void                       draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation);
    virtual eDecorationType            getDecorationType();
    virtual void                       updateWindow(PHLWINDOW);
    virtual void                       damageEntire();
    virtual eDecorationLayer           getDecorationLayer();
    virtual uint64_t                   getDecorationFlags();
    virtual std::string                getDisplayName();

    void                               renderPass(Render::CRenderContext& ctx, PHLMONITOR pMonitor, float a);

    bool                               m_closing = false; // evento de fechamento: a proxima foto e a do fechamento

  private:
    CBox                     lookBox(PHLMONITOR pMonitor); // janela e barra, em pixels do monitor
    void                     copy(Render::CRenderContext& ctx, const CBox& box);

    PHLWINDOWREF             m_pWindow;
    SP<Render::IFramebuffer> m_fb;
    CBox                     m_box;          // onde a copia foi feita
    GLint                    m_rect[4] = {}; // o mesmo retangulo nas coordenadas do GL
    Vector2D                 m_fbSize;       // tamanho do quadro de onde saiu
    bool                     m_valid = false;
};

class CLookPassElement : public IPassElement {
  public:
    CLookPassElement(CMineLook* deco, float a) : m_deco(deco), m_a(a) {}
    virtual ~CLookPassElement() = default;

    virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override;
    virtual bool                          needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    virtual bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    virtual const char* passName() override {
        return "CMineLookPassElement";
    }
    virtual ePassElementType type() override {
        return EK_CUSTOM;
    }

  private:
    CMineLook* m_deco = nullptr;
    float      m_a    = 1.F;
};
