#include "lookDeco.hpp"

#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>

#include <algorithm>

using namespace Render::GL;

CMineLook::CMineLook(PHLWINDOW pWindow) : IHyprWindowDecoration(pWindow), m_pWindow(pWindow) {
    ;
}

SDecorationPositioningInfo CMineLook::getPositioningInfo() {
    return {}; // nao ocupa espaco
}

void CMineLook::onPositioningReply(const SDecorationPositioningReply&) {
    ;
}

void CMineLook::draw(Render::CRenderContext& ctx, PHLMONITOR, const float& a, const Render::SWindowRenderPresentation&) {
    // mine: com o vidro a foto do fechamento tambem perderia o vidro, mesmo sem a barra
    if (!(g_pGlobalState->config.enabled->value() || g_pGlobalState->config.glassEnabled->value()) || !validMapped(m_pWindow))
        return;
    Render::IHyprRenderer::addPassElement(ctx, makeUnique<CLookPassElement>(this, a));
}

eDecorationType CMineLook::getDecorationType() {
    return DECORATION_CUSTOM;
}

void CMineLook::updateWindow(PHLWINDOW) {
    ;
}

void CMineLook::damageEntire() {
    ;
}

eDecorationLayer CMineLook::getDecorationLayer() {
    return DECORATION_LAYER_OVER; // depois do conteudo e da borda, antes dos popups
}

uint64_t CMineLook::getDecorationFlags() {
    return 0;
}

std::string CMineLook::getDisplayName() {
    return "MineLook";
}

CBox CMineLook::lookBox(PHLMONITOR pMonitor) {
    const auto PWINDOW    = m_pWindow.lock();
    const auto PWORKSPACE = PWINDOW->m_workspace;
    const auto WSOFF      = PWORKSPACE && !(PWINDOW->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();
    const auto POS        = PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT) + PWINDOW->presentation().floatingOffset() - pMonitor->m_position;
    const auto SIZE       = PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    // a barra (e o que mais reservar espaco) fica fora da caixa da janela
    const auto EXT = g_pDecorationPositioner->getWindowDecorationReserved(PWINDOW);
    return CBox{POS.x - EXT.topLeft.x, POS.y - EXT.topLeft.y, SIZE.x + EXT.topLeft.x + EXT.bottomRight.x, SIZE.y + EXT.topLeft.y + EXT.bottomRight.y}
        .translate(WSOFF)
        .scale(pMonitor->m_scale)
        .round();
}

// copia o retangulo da tela para o buffer da janela. Troca direta no GL: o CFramebufferBindingGuard so acompanha as trocas feitas pelo
// Hyprland, entao as ligacoes de antes voltam a mao (sem isso o resto do quadro ia para a copia)
void CMineLook::copy(Render::CRenderContext& ctx, const CBox& box) {
    const auto SRC = ctx.m_data.currentFB;
    const auto SGL = dynamic_cast<Render::GL::CGLFramebuffer*>(SRC.get());
    if (!SGL || !SRC->isAllocated())
        return;
    // o retangulo nas coordenadas do GL (giro e inversao do monitor) sai do proprio corte do Hyprland
    g_pHyprOpenGL->scissor(ctx, box);
    GLint r[4] = {};
    glGetIntegerv(GL_SCISSOR_BOX, r);
    g_pHyprOpenGL->scissor(ctx, nullptr);
    if (r[2] < 1 || r[3] < 1)
        return;
    if (!m_fb)
        m_fb = g_pHyprRenderer->createFB("minebars-look");
    if (!m_fb->isAllocated() || m_fb->m_size != Vector2D{r[2], r[3]})
        m_fb->alloc(r[2], r[3], SRC->m_drmFormat);
    const auto DGL = dynamic_cast<Render::GL::CGLFramebuffer*>(m_fb.get());
    if (!DGL || !m_fb->isAllocated())
        return;
    GLint drawFB = 0, readFB = 0;
    glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, &drawFB);
    glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &readFB);
    glBindFramebuffer(GL_READ_FRAMEBUFFER, SGL->getFBID());
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, DGL->getFBID());
    glBlitFramebuffer(r[0], r[1], r[0] + r[2], r[1] + r[3], 0, 0, r[2], r[3], GL_COLOR_BUFFER_BIT, GL_NEAREST);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, drawFB);
    glBindFramebuffer(GL_READ_FRAMEBUFFER, readFB);
    m_box    = box;
    m_fbSize = SRC->m_size;
    std::copy(r, r + 4, m_rect);
    m_valid = true;
}

void CMineLook::renderPass(Render::CRenderContext& ctx, PHLMONITOR pMonitor, float a) {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW || !pMonitor)
        return;
    const CBox BOX = lookBox(pMonitor);
    // quadro da tela (tem mascara): so copia, e so com a janela inteira e parada (nao no esmaecer de abrir nem deformada)
    if (ctx.m_data.currentFB && ctx.m_data.currentFB->getStencilTex()) {
        if (a >= 0.999F && !PWINDOW->effects().hasActiveTransformers() && ctx.m_data.renderModif.modifs.empty())
            copy(ctx, BOX);
        return;
    }
    // foto do fechamento: a copia por cima, se a janela nao mudou de lugar desde ela
    if (!m_closing || !m_valid || BOX != m_box || !m_fb || !m_fb->getTexture())
        return;
    m_closing = false;
    // a regiao da copia no quadro da tela, em coordenadas de textura, reescrita para a textura da copia
    const auto UVM = resolveBlurUV(BOX, m_fbSize);
    const auto MAP = [&](const Vector2D& uv) {
        return Vector2D{(uv.x * m_fbSize.x - m_rect[0]) / m_rect[2], (uv.y * m_fbSize.y - m_rect[1]) / m_rect[3]};
    };
    const CRegion CLIP{BOX};
    g_pHyprOpenGL->renderTexture(ctx, m_fb->getTexture(), BOX,
                                 CHyprOpenGLImpl::STextureRenderData{
                                     .damage                      = &CLIP,
                                     .a                           = a,
                                     .round                       = sc<int>(PWINDOW->presentation().rounding() * pMonitor->m_scale),
                                     .roundingPower               = PWINDOW->presentation().roundingPower(),
                                     .allowCustomUV               = true,
                                     .allowDim                    = false,
                                     .primarySurfaceUVTopLeft     = MAP(UVM.pos()),
                                     .primarySurfaceUVBottomRight = MAP(UVM.pos() + UVM.size()),
                                 });
}

std::vector<UP<IPassElement>> CLookPassElement::draw(Render::CRenderContext& ctx) {
    m_deco->renderPass(ctx, ctx.m_data.pMonitor.lock(), m_a);
    return {};
}
