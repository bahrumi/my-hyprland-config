// mine: vidro liquido desenhado pelo compositor atras de cada janela (e da barra), com o visual do preset "pomme".
// Portado do hyprglass (https://github.com/hyprnux/hyprglass, commit 5671438): GlassDecoration, GlassPassElement, GlassRenderer,
// ShaderManager, BuiltInPresets (pomme), WindowGeometry e o observador de commits (BackgroundDamageObserver), so o caminho de janela.
//
// BSD 3-Clause License
//
// Copyright (c) 2025, Jeremy Trufier
//
// Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following
// conditions are met:
//
// 1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
//
// 2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer
//    in the documentation and/or other materials provided with the distribution.
//
// 3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived
//    from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT
// NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL
// THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
// (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
// INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
// OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

#pragma once

#define WLR_USE_UNSTABLE

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include "globals.hpp"

#include <chrono>
#include <optional>
#include <vector>

namespace Glass {
    // folga amostrada em volta da caixa: a refracao da borda e o desfoque puxam o que esta fora dela
    inline constexpr int SAMPLE_PADDING_PX = 60;

    // o retangulo amostrado, em pixels do quadro, e onde ele cai no buffer da amostra (meia resolucao)
    struct SSampleMap {
        int      fullWidth = 1, fullHeight = 1;
        int      width = 1, height = 1;
        int      srcX0 = 0, srcY0 = 0, srcX1 = 1, srcY1 = 1;
        int      readX0 = 0, readY0 = 0, readX1 = 1, readY1 = 1;
        float    scaleX = 1, scaleY = 1;
        Vector2D uvOffset{0.0, 0.0};
        Vector2D uvScale{1.0, 1.0};
        // mine: a parte da amostra com pixels (UV da amostra); fora dela, perto da borda da tela, e preto
        Vector2D validMin{0.0, 0.0}, validMax{1.0, 1.0};
    };

    void init(); // eventos da cena, no PLUGIN_INIT
    void attach(PHLWINDOW window);
    void exit(); // ouvintes, shaders e buffers compartilhados, no PLUGIN_EXIT
    // o vidro vale para a janela agora (chave ligada, sem a tag mine_noglass, translucida, fora de tela cheia)
    bool wanted(PHLWINDOW window);
    // um vertice da malha da lampada magica: x, y de 0 a 1 na caixa de saida; gx, gy o ponto da janela de onde ele veio (px do monitor)
    struct SMeshVertex {
        float x, y, gx, gy;
    };
    // a lampada magica: o vidro na malha deformada, desenhado em target (o quadro de trabalho dela, ja ligado) antes da janela, lendo o
    // fundo de verdade do quadro principal. outBox: a caixa de saida em px do monitor; localBox: a mesma caixa dentro de target
    void meshGlass(Render::CRenderContext& ctx, PHLWINDOW window, const SP<Render::IFramebuffer>& target, const CBox& outBox, const CBox& localBox,
                   const std::vector<SMeshVertex>& verts, float alpha);
}

class CMineGlass : public IHyprWindowDecoration {
  public:
    CMineGlass(PHLWINDOW);
    virtual ~CMineGlass();

    virtual SDecorationPositioningInfo getPositioningInfo();
    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);
    virtual void                       draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation);
    virtual eDecorationType            getDecorationType();
    virtual void                       updateWindow(PHLWINDOW);
    virtual void                       damageEntire();
    virtual eDecorationLayer           getDecorationLayer();
    virtual uint64_t                   getDecorationFlags();
    virtual std::string                getDisplayName();

    PHLWINDOW                          owner() const;
    void                               renderPass(Render::CRenderContext& ctx, PHLMONITOR monitor, float a);
    // dentro do quadro que a lampada magica deforma ou da foto do fechamento: a amostra guardada, sem amostrar de novo
    void                               renderFrozen(Render::CRenderContext& ctx, PHLMONITOR monitor);
    // a malha da lampada magica (Glass::meshGlass)
    void                               renderMesh(Render::CRenderContext& ctx, PHLMONITOR monitor, const SP<Render::IFramebuffer>& target, const CBox& outBox,
                                                  const CBox& localBox, const std::vector<Glass::SMeshVertex>& verts, float alpha);
    // a amostra guardada nao serve neste quadro (puro: chamado do needsLiveBlur e do renderPass)
    bool                               wantsResample(Render::CRenderContext& ctx, PHLMONITOR monitor, const CBox& box) const;
    // caixa do vidro (janela e barra), em pixels do monitor
    std::optional<CBox>                glassBox(PHLMONITOR monitor) const;
    // a parte da caixa que a amostra cobre (janela opaca com barra: a faixa e o alcance da refracao), em pixels do monitor
    std::optional<CBox>                sampleBox(PHLMONITOR monitor) const;
    // algo atras mudou: amostra de novo (no maximo 30 vezes por segundo)
    void                               markDirty();
    void                               flushDeferred(std::chrono::steady_clock::time_point now);
    // a chave, a tag ou a tela cheia mudaram
    void                               refresh();
    bool                               isCurrentPass(uint64_t serial, uint32_t index) const {
        return serial == 0 || (serial == m_frameSerial && index == m_queueIndex);
    }

    WP<CMineGlass>                     m_self;

  private:
    PHLWINDOWREF                                         m_window;
    SP<Render::IFramebuffer>                             m_sample;
    Glass::SSampleMap                                    m_map;
    SP<Render::IFramebuffer>                             m_meshSample; // o fundo sob a lampada magica, amostrado a cada quadro
    Glass::SSampleMap                                    m_meshMap;
    bool                                                 m_hasCache = false;
    bool                                                 m_sampleStrip = false; // a amostra guardada e so da faixa da barra
    bool                                                 m_dirty    = false;
    bool                                                 m_noBlur   = false; // no_blur posto por nos
    MONITORID                                            m_cacheMonitor = -1;
    uint64_t                                             m_cacheGen     = 0;
    Vector2D                                             m_lastPos, m_lastSize;
    std::chrono::steady_clock::time_point                m_lastDirty{};
    std::optional<std::chrono::steady_clock::time_point> m_deferredAt;
    uint64_t                                             m_frameSerial = 0;
    uint32_t                                             m_queueIndex  = 0;

    void                                                 syncNoBlur(bool on);
};

class CMineGlassPassElement : public IPassElement {
  public:
    struct SData {
        WP<CMineGlass> deco;
        float          a           = 1.F;
        uint64_t       frameSerial = 0; // 0 = sem dedupe (fora do quadro do monitor)
        uint32_t       queueIndex  = 0;
        bool           frozen      = false; // na lampada magica ou na foto do fechamento (renderFrozen)
    };

    CMineGlassPassElement(const SData& data) : m_data(data) {}
    virtual ~CMineGlassPassElement() = default;

    virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override;
    virtual bool                          needsLiveBlur(Render::CRenderContext& ctx) override;
    virtual bool                          needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    virtual std::optional<CBox> boundingBox(Render::CRenderContext& ctx) override;
    virtual const char*         passName() override {
        return "CMineGlassPassElement";
    }
    virtual ePassElementType type() override {
        return EK_CUSTOM;
    }

  private:
    std::optional<CBox> paddedLogicalBox(Render::CRenderContext& ctx) const;
    SData               m_data;
};
