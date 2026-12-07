// mine: o que o vidro das janelas (glass.cpp) divide com o vidro das camadas (glassLayer.cpp). Portado do hyprglass
// (https://github.com/hyprnux/hyprglass, commit 5671438): GlassRenderer.hpp, GlassLayerSurface.hpp, GlassSnapshotElement.hpp.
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

#include <array>
#include "glass.hpp"

#include <GLES3/gl32.h>
#include <hyprland/src/event/EventBus.hpp>

class CWLSurfaceResource;

namespace GlassCore {
    // a mascara de uma camada: o desenho dela num buffer do tamanho do monitor (o alfa corta o vidro, a cor vai por cima) e, no modo
    // contorno, o campo de distancia do que ela desenha (SMaskInfo do original, so o modo alpha)
    struct SLayerMask {
        GLuint   tex = 0;
        Vector2D uvOffset{0.0, 0.0}; // UV da caixa -> UV do buffer
        Vector2D uvScale{1.0, 1.0};
        float    threshold = 0.F;
        float    coverage  = 0.F;
        GLuint   contourTex = 0; // 0 = sem contorno: a borda e o retangulo da camada
        Vector2D contourUVScale{1.0, 1.0};
        float    contourReferencePx = 0.F;
        float    contourReachPx     = 0.F;
    };

    bool              compileShaders();
    GLuint            fbId(const SP<Render::IFramebuffer>& fb);
    // um desenho que nao e o quadro do proprio monitor (copia de tela, foto, captura de workspace)
    bool              foreign(Render::CRenderContext& ctx);
    Glass::SSampleMap sampleMapFor(const CBox& box, const Vector2D& fbSize, int downscale);
    // todo pixel de box (recortado ao quadro) esta no dano
    bool              damageCovers(const CBox& box, const SP<Render::IFramebuffer>& fb, const CRegion& damage);
    // todo pixel que a amostra de box le esta no dano
    bool              sampleCovered(const CBox& box, const SP<Render::IFramebuffer>& fb, const CRegion& damage);
    void              sampleBackground(SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& source, const CBox& box, Glass::SSampleMap& out);
    void              blurBackground(const SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& caller, const Glass::SSampleMap& map);
    // com mask: o vidro de camada, com o desenho dela por cima no mesmo passe
    void              applyGlass(Render::CRenderContext& ctx, const SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& target, const CBox& box, float alpha,
                                 float radius, float roundingPower, const Glass::SSampleMap& map, float monitorScale, bool dark, const SLayerMask* mask = nullptr,
                                 const std::array<float, 4>* barInset = nullptr, // janelas: topo, direita, base, esquerda reservados (px)
                                 const CBox* clip = nullptr);                      // so desenha dentro desta caixa (janela opaca: a faixa da barra)
    uint64_t          generationOf(const PHLMONITOR& m);
    bool              anyWorkspaceAnimating(const PHLMONITOR& m);
    void              deferResample(std::chrono::steady_clock::time_point deadline);
    bool              darkTheme();
}

// mine: o vidro das camadas layer-shell (glassLayer.cpp)
namespace GlassLayer {
    void init();
    void exit();
    // as chaves mudaram: o desfoque das camadas volta ou sai
    void refresh();
    void invalidate(); // um parametro do vidro mudou: todas as camadas amostram de novo
    // RENDER_BEGIN e RENDER_PRE_WINDOWS: a foto do fundo sem janelas, das camadas com xray
    void stage(const Event::SRenderStageEvent& e);
    // commit de uma superficie (o observador do glass.cpp): rootLayer e owner, a camada e a janela donas (ou nulas); damaged, global
    void onCommit(const SP<CWLSurfaceResource>& res, const PHLLS& rootLayer, const PHLWINDOW& owner, const CBox& damaged);
    void flushDeferred(std::chrono::steady_clock::time_point now);
}
