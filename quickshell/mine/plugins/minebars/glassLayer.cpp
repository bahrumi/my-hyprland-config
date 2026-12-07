// mine: vidro liquido nas camadas layer-shell do shell (moldura, barras, popups). Portado do hyprglass
// (https://github.com/hyprnux/hyprglass, commit 5671438): o caminho de camadas de main.cpp (o gancho em renderLayer), GlassLayerSurface,
// GlassLayerPassElement, GlassLayerCompositeElement, GlassSnapshotElement (x-ray) e Contour (o campo do contorno), so a camada em si
// (sem os popups dela), so o modo alpha e o contorno (sem o modo de regiao e as formas fixas), com o preset das janelas.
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

#include "glassCore.hpp"
#include "glassShaders.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/rule/layerRule/LayerRuleApplicator.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/plugins/HookSystem.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Shader.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <GLES3/gl32.h>
#include <drm_fourcc.h>
#include <dlfcn.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <memory>
#include <sstream>
#include <unordered_map>
#include <unordered_set>

using namespace GlassCore;
using namespace Render::GL;

namespace {
    // os mesmos do vidro das janelas (glass.cpp): o contorno mede a borda e o bisel com eles
    constexpr float EDGE_THICKNESS = 0.024F;
    constexpr float BEVEL_SIZE     = 2.5F;
    // sem a regra ignore_alpha na camada: o alfa a partir do qual o desenho dela ganha vidro (sombras fracas ficam de fora)
    constexpr float DEFAULT_THRESHOLD = 0.25F;
    // layers:live_resample_fps do hyprglass
    constexpr auto RESAMPLE_INTERVAL = std::chrono::nanoseconds(1'000'000'000 / 30);
    // a foto do fundo (x-ray) some depois de ~10 s a 60 Hz sem ninguem pedir
    constexpr uint64_t SNAPSHOT_IDLE_FRAMES = 600;

    // ---- campo do contorno (Contour.hpp/.cpp) ----
    namespace Contour {
        // edge_thickness e uma fracao disto (no maximo o lado menor da camada): um cartao numa camada de tela cheia tem borda de cartao
        constexpr float REFERENCE_SIZE_LOGICAL = 160.0F;
        // o alcance do campo, em larguras de borda: os efeitos somem bem antes
        constexpr float REACH_PER_BEZEL = 4.0F;
        constexpr float REACH_MIN_PX    = 16.0F;
        constexpr float REACH_MAX_PX    = 256.0F;
        // o custo de uma reconstrucao: texels, alcance da transformada e trabalho total
        constexpr int  MAX_TEXELS       = 1'000'000;
        constexpr int  MAX_REACH_TEXELS = 64;
        constexpr long MAX_WORK         = 24'000'000;
        constexpr int  MAX_DIVISOR      = 8;
        constexpr int  MAX_FIELD_SIDE   = 8192;
        // o gaussiano que arredonda os vincos onde as distancias de duas bordas se encontram
        constexpr float SMOOTH_SIGMA_PER_BEZEL  = 0.3F;
        constexpr float SMOOTH_SIGMA_MIN_PX     = 1.0F;
        constexpr float SMOOTH_SIGMA_MAX_PX     = 12.0F;
        constexpr float SMOOTH_SIGMA_MIN_TEXELS = 0.75F;
        constexpr int   SMOOTH_MAX_RADIUS       = 12;
        // um app que muda todo quadro reconstroi no maximo nesse ritmo; a ultima mudanca de uma rajada vale depois do intervalo
        constexpr std::chrono::milliseconds MIN_REBUILD_INTERVAL{33};
        // mas uma rajada curta (um painel abrindo ou fechando na moldura) reconstroi todo quadro: com o campo velho, a faixa que
        // acabou de crescer ficava "fora" do contorno e saia com a refracao inteira da borda (uma listra andando aos trancos).
        // A rajada acaba depois de BURST_GAP sem mudancas; o que muda sem parar volta ao intervalo depois de LIVE_BURST
        constexpr std::chrono::milliseconds LIVE_BURST{1200};
        constexpr std::chrono::milliseconds BURST_GAP{250};
        // durante o esmaecer de entrada o alfa e grosso demais: esse campo e provisorio
        constexpr float COMPLETE_ALPHA = 0.98F;
        // uma reconstrucao espera um quadro que redesenhe a camada inteira; depois disso para de pedir dano
        constexpr int MAX_UNCOVERED_FRAMES = 6;
        // a distancia com sinal precisa de float, e o DRM nao tem float de um canal so
        constexpr DRMFormat FIELD_FORMAT = DRM_FORMAT_ABGR16161616F;

        struct SPlan {
            int   boxWidth = 0, boxHeight = 0;
            int   divisor  = 1;
            int   fieldWidth = 0, fieldHeight = 0;
            float referencePx = 0.F, reachPx = 0.F;
            int   reachTexels = 0, smoothRadius = 0;
            float smoothNegHalfInvSigmaSq = 0.F;
            bool  operator==(const SPlan&) const noexcept = default;
        };

        float referencePx(int w, int h, float scale) {
            return std::min(sc<float>(std::min(w, h)), REFERENCE_SIZE_LOGICAL * (scale > 0 ? scale : 1.F));
        }

        std::optional<SPlan> makePlan(int w, int h, float bezelPx, float rimPx, float scale) {
            if (w < 1 || h < 1 || !std::isfinite(bezelPx) || !std::isfinite(rimPx))
                return std::nullopt;
            SPlan plan;
            plan.boxWidth    = w;
            plan.boxHeight   = h;
            plan.referencePx = referencePx(w, h, scale);
            plan.reachPx     = std::clamp(std::max(REACH_PER_BEZEL * std::max(bezelPx, 0.F), 2.F * std::max(rimPx, 0.F)), REACH_MIN_PX, REACH_MAX_PX);
            for (int divisor = 1; divisor <= MAX_DIVISOR; divisor *= 2) {
                const long FW    = (w + divisor - 1) / divisor;
                const long FH    = (h + divisor - 1) / divisor;
                const int  REACH = sc<int>(std::ceil(plan.reachPx / sc<float>(divisor)));
                if (FW * FH > MAX_TEXELS || FW > MAX_FIELD_SIDE || FH > MAX_FIELD_SIDE || REACH > MAX_REACH_TEXELS)
                    continue;
                if (FW * FH * REACH > MAX_WORK && divisor < MAX_DIVISOR)
                    continue;
                plan.divisor                 = divisor;
                plan.fieldWidth              = sc<int>(FW);
                plan.fieldHeight             = sc<int>(FH);
                plan.reachTexels             = REACH;
                const float SIGMAPX          = std::clamp(SMOOTH_SIGMA_PER_BEZEL * std::max(bezelPx, 0.F), SMOOTH_SIGMA_MIN_PX, SMOOTH_SIGMA_MAX_PX);
                const float SIGMATEX         = std::max(SIGMAPX / sc<float>(divisor), SMOOTH_SIGMA_MIN_TEXELS);
                plan.smoothRadius            = std::min(sc<int>(std::ceil(3.F * SIGMATEX)), SMOOTH_MAX_RADIUS);
                plan.smoothNegHalfInvSigmaSq = -0.5F / (SIGMATEX * SIGMATEX);
                return plan;
            }
            return std::nullopt;
        }

        // do que um campo depende alem do plano
        struct SBuildKey {
            SPlan plan;
            float threshold   = 0.F;
            bool  provisional = false;
            int   boxX = 0, boxY = 0; // so com parte da caixa fora da tela
            bool  operator==(const SBuildKey&) const noexcept = default;
        };
    }

    struct SContourPrograms {
        SP<CShader> seed, edt, smooth, pack;
        struct {
            GLint tex = -1, boxOffsetPx = -1, boxSizePx = -1, sourceSizePx = -1, divisor = -1, threshold = -1;
        } seedU;
        struct {
            GLint tex = -1, fieldSize = -1, direction = -1, reachTexels = -1, resolveSigned = -1, texelPx = -1, reachPx = -1;
        } edtU;
        struct {
            GLint tex = -1, fieldSize = -1, direction = -1, radius = -1, negHalfInvSigmaSq = -1;
        } smoothU;
        struct {
            GLint tex = -1, fieldSize = -1, texelPx = -1;
        } packU;
    };

    // a foto de um monitor com o fundo sem janelas (depois das camadas de fundo e de baixo), para as camadas com xray
    struct SSnapshot {
        SP<Render::IFramebuffer> fb;
        CRegion                  valid; // pixels que ainda tem o fundo atual: o dano de cada quadro corta, cada copia repoe
        uint64_t                 frames = 0, lastRequest = 0, queued = 0;
    };

    class CLayerGlass;

    struct SLayerGlobal {
        CFunctionHook*                                                hook = nullptr;
        std::unordered_map<const void*, std::shared_ptr<CLayerGlass>> layers;
        std::string                                                   namesRaw;
        bool                                                          namesParsed = false;
        std::unordered_set<std::string>                               names;
        std::unordered_map<MONITORID, SP<Render::IFramebuffer>>       temp; // onde a camada e desenhada (uma por vez), por monitor
        std::unordered_map<MONITORID, SSnapshot>                      snapshots;
        std::unordered_map<MONITORID, uint64_t>                       bgGeneration; // o fundo sem janelas mudou sem commit
        SContourPrograms                                              contour;
        bool                                                          contourTried = false, contourOk = false, contourUnavailable = false;
        std::optional<bool>                                           fieldSupported;
        SP<Render::IFramebuffer>                                      scratchA, scratchB; // os passes do campo, divididos
        int                                                           scratchUsers = 0;
        std::vector<CHyprSignalListener>                              listeners;
        // ordem de desenho do ultimo quadro de cada camada: no mesmo nivel, a desenhada antes fica embaixo
        std::unordered_map<const void*, uint64_t>                     order;
        uint64_t                                                      orderSeq = 0;
    } L;

    void bumpBackground(const PHLMONITOR& m) {
        if (m)
            L.bgGeneration[m->m_id]++;
    }

    uint64_t backgroundGeneration(const PHLMONITOR& m) {
        if (!m)
            return 0;
        const auto IT = L.bgGeneration.find(m->m_id);
        return IT == L.bgGeneration.end() ? 0 : IT->second;
    }

    // glass_layers: nomes de namespace separados por virgula
    const std::unordered_set<std::string>& layerNames() {
        const std::string RAW = g_pGlobalState->config.glassLayers->value();
        if (L.namesParsed && RAW == L.namesRaw)
            return L.names;
        L.namesParsed = true;
        L.namesRaw    = RAW;
        L.names.clear();
        std::stringstream ss(RAW);
        std::string       item;
        while (std::getline(ss, item, ',')) {
            const auto B = item.find_first_not_of(" \t");
            const auto E = item.find_last_not_of(" \t");
            if (B != std::string::npos)
                L.names.insert(item.substr(B, E - B + 1));
        }
        return L.names;
    }

    bool wantedLayer(const PHLLS& ls) {
        return ls && g_pGlobalState->config.glassEnabled->value() && layerNames().contains(ls->m_namespace);
    }

    // ---- contorno: programas e campo ----
    const SContourPrograms* contourPrograms() {
        if (L.contourTried)
            return L.contourOk ? &L.contour : nullptr;
        L.contourTried = true;
        auto&      c   = L.contour;
        const auto V   = g_pHyprOpenGL->m_shaders->TEXVERTSRC;
        c.seed         = makeShared<CShader>();
        c.edt          = makeShared<CShader>();
        c.smooth       = makeShared<CShader>();
        c.pack         = makeShared<CShader>();
        // dynamic: um programa recusado pelo driver devolve false em vez de derrubar o compositor
        if (!c.seed->createProgram(V, GlassShaders::CONTOUR_SEED, true, true) || !c.edt->createProgram(V, GlassShaders::CONTOUR_EDT, true, true) ||
            !c.smooth->createProgram(V, GlassShaders::CONTOUR_SMOOTH, true, true) || !c.pack->createProgram(V, GlassShaders::CONTOUR_PACK, true, true)) {
            HyprlandAPI::addNotification(PHANDLE, "[minebars] os shaders do contorno nao compilaram; as camadas ficam com o retangulo", CHyprColor{1.0, 0.6, 0.2, 1.0},
                                         8000);
            return nullptr;
        }
        const auto LOC = [](const SP<CShader>& s, const char* n) { return glGetUniformLocation(s->program(), n); };
        c.seedU        = {LOC(c.seed, "tex"), LOC(c.seed, "boxOffsetPx"), LOC(c.seed, "boxSizePx"), LOC(c.seed, "sourceSizePx"), LOC(c.seed, "divisor"),
                          LOC(c.seed, "threshold")};
        c.edtU         = {LOC(c.edt, "tex"),         LOC(c.edt, "fieldSize"), LOC(c.edt, "direction"), LOC(c.edt, "reachTexels"), LOC(c.edt, "resolveSigned"),
                          LOC(c.edt, "texelPx"),     LOC(c.edt, "reachPx")};
        c.smoothU      = {LOC(c.smooth, "tex"), LOC(c.smooth, "fieldSize"), LOC(c.smooth, "direction"), LOC(c.smooth, "radius"), LOC(c.smooth, "negHalfInvSigmaSq")};
        c.packU        = {LOC(c.pack, "tex"), LOC(c.pack, "fieldSize"), LOC(c.pack, "texelPx")};
        L.contourOk    = true;
        return &L.contour;
    }

    // alvos de render em meio float: do GLES 3.2, ou pela extensao (alocar um que a GPU nao desenha derrubaria o compositor)
    bool gpuSupportsField() {
        if (L.fieldSupported)
            return *L.fieldSupported;
        GLint major = 0, minor = 0;
        glGetIntegerv(GL_MAJOR_VERSION, &major);
        glGetIntegerv(GL_MINOR_VERSION, &minor);
        bool ok = major > 3 || (major == 3 && minor >= 2);
        if (!ok) {
            GLint count = 0;
            glGetIntegerv(GL_NUM_EXTENSIONS, &count);
            for (GLint i = 0; i < count && !ok; i++) {
                const auto* NAME = reinterpret_cast<const char*>(glGetStringi(GL_EXTENSIONS, i));
                ok               = NAME && std::string_view(NAME) == "GL_EXT_color_buffer_float";
            }
        }
        L.fieldSupported = ok;
        return ok;
    }

    // os alvos divididos so crescem (realocar a cada camada seria pior), ate o orcamento do campo
    bool ensureFieldFB(SP<Render::IFramebuffer>& fb, const char* name, int w, int h, bool growOnly) {
        if (!fb)
            fb = g_pHyprRenderer->createFB(name);
        if (growOnly) {
            const int CW = sc<int>(fb->m_size.x), CH = sc<int>(fb->m_size.y);
            const int GW = std::max(w, CW), GH = std::max(h, CH);
            if (sc<long>(GW) * GH <= Contour::MAX_TEXELS) {
                w = GW;
                h = GH;
            } else if (CW >= w && CH >= h) {
                w = CW;
                h = CH;
            }
        }
        if (fb->m_size.x != w || fb->m_size.y != h || fb->m_drmFormat != Contour::FIELD_FORMAT)
            fb->alloc(w, h, Contour::FIELD_FORMAT);
        if (!fb->isAllocated() || !fb->getTexture()) {
            fb.reset();
            return false;
        }
        return true;
    }

    // o campo de uma camada e quando ele fica velho (Contour::CField)
    class CField {
      public:
        ~CField() {
            release();
        }
        bool pending() const {
            return m_requested && (!m_field || m_dirty);
        }
        bool held() const {
            return sc<bool>(m_field);
        }
        bool wantsBuild(const Contour::SBuildKey& key) const {
            return !m_field || m_dirty || key != m_key;
        }
        bool usableFor(const Contour::SPlan& plan) const {
            return m_field && m_key.plan == plan;
        }
        enum class EInvalidation { None, Now, Deferred };
        EInvalidation invalidate(std::chrono::steady_clock::time_point now) {
            if (!m_requested)
                return EInvalidation::None;
            m_uncovered = 0;
            if (now - m_lastChange > Contour::BURST_GAP)
                m_burstStart = now;
            m_lastChange = now;
            if (m_dirty)
                return EInvalidation::None;
            if (!m_field) {
                m_dirty = true;
                return EInvalidation::None;
            }
            const bool LIVE = now - m_burstStart < Contour::LIVE_BURST;
            if (!LIVE && now - m_lastBuild < Contour::MIN_REBUILD_INTERVAL) {
                m_deferredAt = m_lastBuild + Contour::MIN_REBUILD_INTERVAL;
                return EInvalidation::Deferred;
            }
            m_deferredAt.reset();
            m_dirty = true;
            return EInvalidation::Now;
        }
        std::optional<std::chrono::steady_clock::time_point> deferredAt() const {
            return m_deferredAt;
        }
        EInvalidation flushDeferred(std::chrono::steady_clock::time_point now) {
            if (!m_deferredAt)
                return EInvalidation::None;
            if (now < *m_deferredAt)
                return EInvalidation::Deferred;
            m_deferredAt.reset();
            m_dirty     = true;
            m_uncovered = 0;
            return EInvalidation::Now;
        }
        bool noteUncoveredFrame() {
            return ++m_uncovered <= Contour::MAX_UNCOVERED_FRAMES;
        }
        void request() {
            m_requested = true;
        }
        SP<Render::IFramebuffer> framebuffer() const {
            return m_field;
        }

        // o campo a partir do desenho da propria camada (o alfa e o conteudo): semente, distancia exata nos dois eixos, suavizacao nos
        // dois eixos e o campo final com o gradiente
        bool build(const Contour::SBuildKey& key, const SP<Render::IFramebuffer>& layerRender, const CBox& box, float fadeAlpha, const SP<Render::IFramebuffer>& caller) {
            if (!layerRender || !layerRender->getTexture() || !caller || L.contourUnavailable)
                return false;
            if (!gpuSupportsField()) {
                L.contourUnavailable = true;
                HyprlandAPI::addNotification(PHANDLE, "[minebars] a GPU nao desenha o campo do contorno; as camadas ficam com o retangulo", CHyprColor{1.0, 0.6, 0.2, 1.0},
                                             8000);
                return false;
            }
            // antes de qualquer ligacao do GL: compilar religa o VAO
            const auto* P = contourPrograms();
            if (!P) {
                L.contourUnavailable = true;
                return false;
            }
            const auto& plan = key.plan;
            const bool  OK   = ensureFieldFB(m_field, "minebars-glass-contour", plan.fieldWidth, plan.fieldHeight, false) &&
                ensureFieldFB(L.scratchA, "minebars-glass-contour-a", plan.fieldWidth, plan.fieldHeight, true) &&
                ensureFieldFB(L.scratchB, "minebars-glass-contour-b", plan.fieldWidth, plan.fieldHeight, true);
            if (m_field && !m_counted) {
                m_counted = true;
                L.scratchUsers++;
            }
            if (!OK) {
                release();
                return false;
            }
            const auto& A = L.scratchA;
            const auto& B = L.scratchB;

            // cada passe escreve o alvo inteiro: corte, mascara ou mistura vazados deixariam texels velhos
            g_pHyprOpenGL->setCapStatus(GL_SCISSOR_TEST, false);
            if (glIsEnabled(GL_SCISSOR_TEST))
                glDisable(GL_SCISSOR_TEST);
            g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
            if (glIsEnabled(GL_STENCIL_TEST))
                glDisable(GL_STENCIL_TEST);
            g_pHyprRenderer->blend(false);
            g_pHyprOpenGL->setViewport(0, 0, plan.fieldWidth, plan.fieldHeight);
            g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);

            static constexpr std::array<float, 9> FULLSCREEN = {2.0F, 0.0F, 0.0F, 0.0F, 2.0F, 0.0F, -1.0F, -1.0F, 1.0F};
            const float                            FW = sc<float>(plan.fieldWidth), FH = sc<float>(plan.fieldHeight), DIV = sc<float>(plan.divisor);
            const auto                             pass = [&](const SP<CShader>& program, const SP<Render::IFramebuffer>& target, const SP<Render::IFramebuffer>& source,
                                  auto&& setUniforms) {
                auto shader = g_pHyprOpenGL->useShader(program);
                shader->setUniformMatrix3fv(SHADER_PROJ, 1, GL_FALSE, FULLSCREEN);
                setUniforms();
                glBindVertexArray(shader->getUniformLocation(SHADER_SHADER_VAO));
                g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(target));
                source->getTexture()->bind();
                glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
            };

            // 1. quais texels ficam dentro: o alfa contra o limiar, vezes o esmaecer (a forma vale no meio de um esmaecer)
            pass(P->seed, A, layerRender, [&] {
                glUniform1i(P->seedU.tex, 0);
                glUniform2f(P->seedU.boxOffsetPx, box.x, box.y);
                glUniform2f(P->seedU.boxSizePx, plan.boxWidth, plan.boxHeight);
                glUniform2f(P->seedU.sourceSizePx, layerRender->m_size.x, layerRender->m_size.y);
                glUniform1f(P->seedU.divisor, DIV);
                glUniform1f(P->seedU.threshold, key.threshold * std::clamp(fadeAlpha, 0.F, 1.F));
            });
            // 2-3. a distancia exata, um eixo e depois o outro; o ultimo resolve o sinal
            const auto EDT = [&] {
                glUniform1i(P->edtU.tex, 0);
                glUniform2f(P->edtU.fieldSize, FW, FH);
                glUniform1i(P->edtU.reachTexels, plan.reachTexels);
                glUniform1f(P->edtU.texelPx, DIV);
                glUniform1f(P->edtU.reachPx, plan.reachPx);
            };
            pass(P->edt, B, A, [&] {
                EDT();
                glUniform2f(P->edtU.direction, 0.F, 1.F);
                glUniform1i(P->edtU.resolveSigned, 0);
            });
            pass(P->edt, A, B, [&] {
                EDT();
                glUniform2f(P->edtU.direction, 1.F, 0.F);
                glUniform1i(P->edtU.resolveSigned, 1);
            });
            // 4-5. arredonda os vincos
            const auto SMOOTH = [&] {
                glUniform1i(P->smoothU.tex, 0);
                glUniform2f(P->smoothU.fieldSize, FW, FH);
                glUniform1i(P->smoothU.radius, plan.smoothRadius);
                glUniform1f(P->smoothU.negHalfInvSigmaSq, plan.smoothNegHalfInvSigmaSq);
            };
            pass(P->smooth, B, A, [&] {
                SMOOTH();
                glUniform2f(P->smoothU.direction, 1.F, 0.F);
            });
            pass(P->smooth, A, B, [&] {
                SMOOTH();
                glUniform2f(P->smoothU.direction, 0.F, 1.F);
            });
            // 6. o campo que o vidro le: distancia e gradiente
            pass(P->pack, m_field, A, [&] {
                glUniform1i(P->packU.tex, 0);
                glUniform2f(P->packU.fieldSize, FW, FH);
                glUniform1f(P->packU.texelPx, DIV);
            });

            // o estado de cada fronteira de elemento do Hyprland
            g_pHyprRenderer->blend(true);
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(caller));
            glBindVertexArray(0);
            g_pHyprOpenGL->setViewport(0, 0, sc<int>(caller->m_size.x), sc<int>(caller->m_size.y));

            m_key       = key;
            m_dirty     = false;
            m_uncovered = 0;
            m_deferredAt.reset();
            m_lastBuild = std::chrono::steady_clock::now();
            return true;
        }

        void release() {
            if (!m_field && !m_requested && !m_counted)
                return;
            m_field.reset();
            m_key       = {};
            m_requested = false;
            m_dirty     = false;
            m_uncovered = 0;
            m_deferredAt.reset();
            if (!m_counted)
                return;
            m_counted = false;
            if (--L.scratchUsers <= 0) {
                L.scratchUsers = 0;
                L.scratchA.reset();
                L.scratchB.reset();
            }
        }

      private:
        SP<Render::IFramebuffer>                             m_field;
        Contour::SBuildKey                                   m_key;
        bool                                                 m_requested = false, m_dirty = false, m_counted = false;
        int                                                  m_uncovered = 0;
        std::chrono::steady_clock::time_point                m_lastBuild{}, m_lastChange{}, m_burstStart{};
        std::optional<std::chrono::steady_clock::time_point> m_deferredAt;
    };

    // ---- a foto do fundo sem janelas (GlassSnapshotElement) ----
    bool snapshotMatches(const SP<Render::IFramebuffer>& snap, const SP<Render::IFramebuffer>& frame) {
        return snap && frame && snap->m_size == frame->m_size && snap->m_drmFormat == frame->m_drmFormat;
    }

    void requestSnapshot(const PHLMONITOR& m) {
        if (!m)
            return;
        auto& snap       = L.snapshots[m->m_id];
        snap.lastRequest = snap.frames;
    }

    SP<Render::IFramebuffer> snapshotCovering(const PHLMONITOR& m, const SP<Render::IFramebuffer>& frame, const CBox& box) {
        if (!m)
            return nullptr;
        const auto IT = L.snapshots.find(m->m_id);
        if (IT == L.snapshots.end() || !snapshotMatches(IT->second.fb, frame) || !sampleCovered(box, IT->second.fb, IT->second.valid))
            return nullptr;
        return IT->second.fb;
    }

    class CSnapshotElement : public IPassElement {
      public:
        std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
            const auto MON    = ctx.m_data.pMonitor.lock();
            const auto SOURCE = ctx.m_data.currentFB;
            if (!MON || !SOURCE)
                return {};
            const auto IT = L.snapshots.find(MON->m_id);
            if (IT == L.snapshots.end() || !snapshotMatches(IT->second.fb, SOURCE))
                return {};
            // so o dano deste elemento tem o fundo recem-desenhado (o resto do quadro e velho, e o dano coberto nao foi desenhado)
            CRegion copied = ctx.m_data.damage.copy();
            copied.intersect(CBox{{}, MON->m_transformedSize});
            copied.intersect(CBox{{}, SOURCE->m_size});
            if (copied.empty())
                return {};
            // o corte do dano do passe cortaria a copia
            g_pHyprOpenGL->setCapStatus(GL_SCISSOR_TEST, false);
            if (glIsEnabled(GL_SCISSOR_TEST))
                glDisable(GL_SCISSOR_TEST);
            g_pHyprOpenGL->bindFramebuffer(GL_READ_FRAMEBUFFER, fbId(SOURCE));
            g_pHyprOpenGL->bindFramebuffer(GL_DRAW_FRAMEBUFFER, fbId(IT->second.fb));
            for (const auto& r : copied.getRects())
                glBlitFramebuffer(r.x1, r.y1, r.x2, r.y2, r.x1, r.y1, r.x2, r.y2, GL_COLOR_BUFFER_BIT, GL_NEAREST);
            IT->second.valid.add(copied);
            SOURCE->bind();
            return {};
        }
        bool needsLiveBlur(Render::CRenderContext&) override {
            return false;
        }
        bool needsPrecomputeBlur(Render::CRenderContext&) override {
            return false;
        }
        const char* passName() override {
            return "CMineGlassSnapshotElement";
        }
        ePassElementType type() override {
            return EK_CUSTOM;
        }
    };

    // ---- o vidro de uma camada (CGlassLayerSurface) ----
    class CLayerGlass {
      public:
        explicit CLayerGlass(PHLLS ls) : m_layer(ls) {}

        ~CLayerGlass() {
            holdBlur(false);
            m_field.release();
            // o lugar onde o vidro estava e redesenhado sem ele
            if (g_pHyprRenderer && m_lastSize.x > 0 && m_lastSize.y > 0 && std::isfinite(m_lastPos.x) && std::isfinite(m_lastPos.y))
                g_pHyprRenderer->damageBox(CBox{m_lastPos, m_lastSize}.expand(Glass::SAMPLE_PADDING_PX));
        }

        PHLLS layer() const {
            return m_layer.lock();
        }

        std::optional<CBox> globalBox() const {
            const auto LS = m_layer.lock();
            if (!LS)
                return std::nullopt;
            return CBox{LS->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT), LS->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT)};
        }

        // a caixa em pixels do monitor: onde a amostra, a mascara e a composicao sao calculadas
        std::optional<CBox> pixelBox(const PHLMONITOR& m) const {
            auto box = globalBox();
            if (!box || !m)
                return std::nullopt;
            box->translate(-m->m_position).scale(m->m_scale).round().noNegativeSize();
            if (!std::isfinite(box->x) || !std::isfinite(box->y) || !std::isfinite(box->w) || !std::isfinite(box->h) || box->w <= 0 || box->h <= 0)
                return std::nullopt;
            return box;
        }

        std::optional<CBox> paddedLogicalBox(const PHLMONITOR& m) const {
            auto box = pixelBox(m);
            if (!box)
                return std::nullopt;
            const float SCALE = m->m_scale > 0 ? m->m_scale : 1.F;
            box->scale(1.0 / SCALE).expand(Glass::SAMPLE_PADDING_PX / SCALE).noNegativeSize().round();
            if (box->w <= 0 || box->h <= 0)
                return std::nullopt;
            return box;
        }

        // a regra xray da camada: o vidro mostra so o fundo (wallpaper e camadas de baixo), como o desfoque do Hyprland faria
        bool xray() const {
            const auto LS = m_layer.lock();
            return LS && LS->m_layer > ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM && LS->m_ruleApplicator && LS->m_ruleApplicator->xray().valueOrDefault();
        }

        // a regra ignore_alpha (o shell a mantem logo abaixo da opacidade do preenchimento, para as sombras ficarem de fora)
        float threshold() const {
            const auto LS = m_layer.lock();
            if (LS && LS->m_ruleApplicator && LS->m_ruleApplicator->ignoreAlpha().hasValue())
                return std::clamp(sc<float>(LS->m_ruleApplicator->ignoreAlpha().valueOrDefault()), 0.001F, 1.F);
            return DEFAULT_THRESHOLD;
        }

        bool contentAnimating() const {
            const auto LS = m_layer.lock();
            return LS &&
                (LS->positionAnimation()->isBeingAnimated() || LS->sizeAnimation()->isBeingAnimated() ||
                 LS->alpha()[Desktop::View::LS_ALPHA_FADE]->isBeingAnimated());
        }

        bool holdsContour() const {
            return m_field.held();
        }

        // o desfoque do Hyprland nesta camada cobriria o vidro: sai enquanto o vidro estiver nela (no_blur das janelas)
        void holdBlur(bool on) {
            const auto LS = m_layer.lock();
            if (!LS || !LS->m_ruleApplicator)
                return;
            if (on) {
                if (m_blurHeld && !LS->m_ruleApplicator->blur().valueOrDefault())
                    return;
                LS->m_ruleApplicator->blur().set(false, Desktop::Types::PRIORITY_SET_PROP);
                m_blurHeld = true;
            } else if (m_blurHeld) {
                LS->m_ruleApplicator->blur().unset(Desktop::Types::PRIORITY_SET_PROP);
                m_blurHeld = false;
                damageSampleRegion();
            }
        }

        uint64_t generation(const PHLMONITOR& m, bool xr) const {
            return xr ? backgroundGeneration(m) : generationOf(m);
        }

        bool wantsResample(const PHLMONITOR& m, const CBox& box, bool xr) const {
            if (!m_hasCache || !m || m->m_id != m_cacheMonitor || xr != m_cacheXray || generation(m, xr) != m_cacheGen || m_dirty)
                return true;
            // um deslize ou esmaecer de workspace move a cena atras sem mudar nada da camada (com xray, as janelas nao contam)
            if (contentAnimating() || (!xr && anyWorkspaceAnimating(m)))
                return true;
            return !m_sampledBox || *m_sampledBox != box;
        }

        // sem o intervalo do markDirty: um parametro mudou e a amostra guardada nao vale mais
        void invalidate() {
            m_dirty = true;
            damageSampleRegion();
        }

        void damageSampleRegion() {
            auto       box = globalBox();
            const auto LS  = m_layer.lock();
            if (!box || !LS)
                return;
            const auto M = LS->m_monitor.lock();
            box->expand(Glass::SAMPLE_PADDING_PX / (M ? M->m_scale : 1.F)).noNegativeSize();
            if (box->w > 0 && box->h > 0 && std::isfinite(box->x) && std::isfinite(box->y))
                g_pHyprRenderer->damageBox(*box);
        }

        void damageIfMoved() {
            const auto BOX = globalBox();
            if (!BOX || BOX->w <= 0 || BOX->h <= 0)
                return;
            const bool MOVED = BOX->pos() != m_lastPos || BOX->size() != m_lastSize;
            const auto LS    = m_layer.lock();
            if (MOVED || contentAnimating() || (LS && !LS->mapped())) {
                m_lastPos  = BOX->pos();
                m_lastSize = BOX->size();
                damageSampleRegion();
            }
        }

        void markDirty() {
            if (m_dirty)
                return;
            const auto NOW = std::chrono::steady_clock::now();
            if (NOW - m_lastDirty < RESAMPLE_INTERVAL) {
                m_deferredAt = m_lastDirty + RESAMPLE_INTERVAL;
                deferResample(*m_deferredAt);
                return;
            }
            m_deferredAt.reset();
            m_lastDirty = NOW;
            m_dirty     = true;
            damageSampleRegion();
        }

        // o desenho da camada mudou: o campo do contorno fica velho
        void markContentChanged() {
            switch (m_field.invalidate(std::chrono::steady_clock::now())) {
                case CField::EInvalidation::Now: damageSampleRegion(); break;
                case CField::EInvalidation::Deferred: deferResample(*m_field.deferredAt()); break;
                default: break;
            }
        }

        void flushDeferred(std::chrono::steady_clock::time_point now) {
            switch (m_field.flushDeferred(now)) {
                case CField::EInvalidation::Now: damageSampleRegion(); break;
                case CField::EInvalidation::Deferred: deferResample(*m_field.deferredAt()); break;
                default: break;
            }
            if (!m_deferredAt)
                return;
            if (now < *m_deferredAt) {
                deferResample(*m_deferredAt);
                return;
            }
            m_deferredAt.reset();
            markDirty();
        }

        std::optional<Contour::SBuildKey> contourKey(const PHLMONITOR& m, const CBox& box, const Vector2D& targetSize, float alpha) const {
            if (!m)
                return std::nullopt;
            constexpr double LARGEST = sc<double>(Contour::MAX_FIELD_SIDE) * Contour::MAX_DIVISOR;
            if (!(box.w <= LARGEST && box.h <= LARGEST && std::abs(box.x) <= LARGEST && std::abs(box.y) <= LARGEST))
                return std::nullopt;
            const int   W = sc<int>(box.w), H = sc<int>(box.h);
            const float SCALE     = m->m_scale > 0 ? m->m_scale : 1.F;
            const float REFERENCE = Contour::referencePx(W, H, SCALE);
            const auto  PLAN      = Contour::makePlan(W, H, EDGE_THICKNESS * REFERENCE, std::max(BEVEL_SIZE * SCALE, 1.F), SCALE);
            if (!PLAN)
                return std::nullopt;
            // parte da caixa fora da tela nao foi desenhada: o campo depende de onde ela esta
            const bool ONSCREEN = box.x >= 0 && box.y >= 0 && box.x + box.w <= targetSize.x && box.y + box.h <= targetSize.y;
            return Contour::SBuildKey{
                .plan        = *PLAN,
                .threshold   = threshold(),
                .provisional = alpha < Contour::COMPLETE_ALPHA,
                .boxX        = ONSCREEN ? 0 : sc<int>(box.x),
                .boxY        = ONSCREEN ? 0 : sc<int>(box.y),
            };
        }

        bool needsContourBuild(Render::CRenderContext& ctx, const PHLMONITOR& m, const CBox& box, float alpha) const {
            if (m_field.pending())
                return true;
            const auto TARGET = ctx.m_data.currentFB;
            if (!m_field.held() || !TARGET || L.contourUnavailable)
                return false;
            const auto KEY = contourKey(m, box, TARGET->m_size, alpha);
            return KEY && m_field.wantsBuild(*KEY);
        }

        // antes da camada: amostra e desfoca o fundo (se mudou) e desvia o desenho dela para o buffer de trabalho, limpo
        void sampleAndRedirect(Render::CRenderContext& ctx, const PHLMONITOR& m, float alpha, bool xr) {
            m_redirected = false;
            if (!compileShaders())
                return;
            const auto LS     = m_layer.lock();
            const auto SOURCE = ctx.m_data.currentFB;
            const auto BOX    = pixelBox(m);
            if (!LS || !SOURCE || !BOX)
                return;

            const bool CHANGED  = wantsResample(m, *BOX, xr);
            const auto SNAPSHOT = xr && CHANGED ? snapshotCovering(m, SOURCE, *BOX) : nullptr;
            const bool COVERED  = !CHANGED || (xr ? sc<bool>(SNAPSHOT) : sampleCovered(*BOX, SOURCE, ctx.m_data.damage));

            if (!LS->mapped()) {
                // no esmaecer de saida uma amostra nova pegaria pixels velhos
                if (!m_hasCache)
                    return;
            } else if (!COVERED) {
                // fora do dano o quadro ainda tem o quadro anterior: pede a folga inteira e usa a amostra velha
                m_dirty = true;
                damageSampleRegion();
                if (!m_hasCache || (xr && !m_cacheXray))
                    return;
            } else if (CHANGED) {
                sampleBackground(m_sample, xr ? SNAPSHOT : SOURCE, *BOX, m_map);
                blurBackground(m_sample, SOURCE, m_map);
                m_hasCache     = true;
                m_cacheXray    = xr;
                m_cacheMonitor = m->m_id;
                m_cacheGen     = generation(m, xr);
                m_sampledBox   = *BOX;
                m_dirty        = false;
            }

            // o desenho da camada vai para um buffer do tamanho do quadro, limpo na caixa dela: o alfa dele e a mascara do vidro.
            // Formato com alfa (o quadro do monitor pode nao ter); em FP16 o do quadro
            const int  W      = sc<int>(SOURCE->m_size.x), H = sc<int>(SOURCE->m_size.y);
            const auto FORMAT = m->useFP16() ? SOURCE->m_drmFormat : DRM_FORMAT_ARGB8888;
            auto&      temp   = L.temp[m->m_id];
            if (!temp)
                temp = g_pHyprRenderer->createFB("minebars-glass-layer");
            if (temp->m_size.x != W || temp->m_size.y != H || temp->m_drmFormat != FORMAT)
                temp->alloc(W, H, FORMAT);
            if (!temp->isAllocated() || !temp->getTexture())
                return;

            m_saved              = SOURCE;
            ctx.m_data.currentFB = temp;
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(temp));
            const CBox CLEAR = BOX->intersection(CBox{0.0, 0.0, sc<double>(W), sc<double>(H)}).noNegativeSize().round();
            if (CLEAR.w > 0 && CLEAR.h > 0) {
                g_pHyprOpenGL->scissor(ctx, CLEAR, false);
                glClearColor(0.F, 0.F, 0.F, 0.F);
                glClear(GL_COLOR_BUFFER_BIT);
                g_pHyprOpenGL->scissor(ctx, nullptr);
            }
            m_redirected = true;
        }

        // o campo em dia para este desenho (uma reconstrucao, quando devida e o quadro redesenha a camada inteira) na mascara
        bool attachContour(Render::CRenderContext& ctx, const PHLMONITOR& m, const CBox& box, float alpha, SLayerMask& mask) {
            if (L.contourUnavailable)
                return false;
            const auto  TARGET = ctx.m_data.currentFB;
            const auto& temp   = L.temp[m->m_id];
            if (!TARGET || !temp)
                return false;
            const auto KEY = contourKey(m, box, TARGET->m_size, alpha);
            if (!KEY)
                return false;
            m_field.request();
            if (m_field.wantsBuild(*KEY)) {
                // o buffer de trabalho so tem o que este quadro redesenhou: o campo precisa da camada inteira
                if (damageCovers(box, TARGET, ctx.m_data.damage)) {
                    if (!m_field.build(*KEY, temp, box, alpha, TARGET) && L.contourUnavailable)
                        return false;
                } else if (m_field.noteUncoveredFrame())
                    damageSampleRegion();
            }
            // um campo velho da mesma geometria ainda e melhor que o retangulo no quadro ou dois ate o proximo
            if (!m_field.usableFor(KEY->plan))
                return false;
            const auto& plan        = KEY->plan;
            mask.contourTex         = m_field.framebuffer()->getTexture()->m_texID;
            mask.contourUVScale     = {box.w / (sc<double>(plan.fieldWidth) * plan.divisor), box.h / (sc<double>(plan.fieldHeight) * plan.divisor)};
            mask.contourReferencePx = plan.referencePx;
            mask.contourReachPx     = plan.reachPx;
            return true;
        }

        // depois da camada: volta ao quadro e desenha o vidro com o desenho dela por cima, cortado pelo alfa
        void compositeAndRestore(Render::CRenderContext& ctx, const PHLMONITOR& m, float alpha) {
            if (m_saved) {
                ctx.m_data.currentFB = m_saved;
                g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(m_saved));
                m_saved.reset();
            }
            // o passe pode descartar o elemento de antes e manter este: sem desvio neste quadro, nada a compor
            if (!m_redirected)
                return;
            m_redirected = false;
            if (!m_hasCache || !m_sample || !m)
                return;
            const auto  TARGET = ctx.m_data.currentFB;
            const auto  BOX    = pixelBox(m);
            const auto& temp   = L.temp[m->m_id];
            if (!TARGET || !BOX || !temp || !temp->getTexture())
                return;

            const double TW = temp->m_size.x, TH = temp->m_size.y;
            SLayerMask   mask{
                  .tex       = temp->getTexture()->m_texID,
                  .uvOffset  = {BOX->x / TW, BOX->y / TH},
                  .uvScale   = {BOX->w / TW, BOX->h / TH},
                // o buffer tem a camada ja com o esmaecer: o limiar e relativo ao alfa do conteudo
                  .threshold = threshold() * std::clamp(alpha, 0.F, 1.F),
            };
            attachContour(ctx, m, *BOX, alpha, mask);
            applyGlass(ctx, m_sample, TARGET, *BOX, alpha, 0.F, 2.F, m_map, m->m_scale, darkTheme(), &mask);
        }

      private:
        PHLLSREF                                             m_layer;
        SP<Render::IFramebuffer>                             m_sample;
        Glass::SSampleMap                                    m_map;
        SP<Render::IFramebuffer>                             m_saved;
        CField                                               m_field;
        bool                                                 m_hasCache = false, m_cacheXray = false, m_dirty = false, m_redirected = false, m_blurHeld = false;
        MONITORID                                            m_cacheMonitor = -1;
        uint64_t                                             m_cacheGen     = 0;
        std::optional<CBox>                                  m_sampledBox;
        Vector2D                                             m_lastPos, m_lastSize;
        std::chrono::steady_clock::time_point                m_lastDirty{};
        std::optional<std::chrono::steady_clock::time_point> m_deferredAt;
    };

    // antes do desenho da camada (CGlassLayerPassElement)
    class CLayerPreElement : public IPassElement {
      public:
        CLayerPreElement(std::shared_ptr<CLayerGlass> state, float a, bool xr) : m_state(std::move(state)), m_a(a), m_xray(xr) {}
        std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
            if (m_state && m_state->layer())
                m_state->sampleAndRedirect(ctx, ctx.m_data.pMonitor.lock(), m_a, m_xray);
            return {};
        }
        std::optional<CBox> boundingBox(Render::CRenderContext& ctx) override {
            return m_state ? m_state->paddedLogicalBox(ctx.m_data.pMonitor.lock()) : std::nullopt;
        }
        // so quando a amostra vai ser refeita (ou o campo construido): o fundo da caixa inteira e redesenhado. Tem de concordar com
        // o boundingBox (live blur sem caixa derruba o compositor)
        bool needsLiveBlur(Render::CRenderContext& ctx) override {
            if (!m_state || !boundingBox(ctx))
                return false;
            const auto M   = ctx.m_data.pMonitor.lock();
            const auto BOX = m_state->pixelBox(M);
            if (!BOX)
                return false;
            if (m_state->needsContourBuild(ctx, M, *BOX, m_a))
                return true;
            if (!m_state->wantsResample(M, *BOX, m_xray))
                return false;
            // uma foto do fundo que ja cobre a caixa e amostrada no lugar do quadro
            return !(m_xray && snapshotCovering(M, ctx.m_data.currentFB, *BOX));
        }
        bool needsPrecomputeBlur(Render::CRenderContext&) override {
            return false;
        }
        const char* passName() override {
            return "CMineGlassLayerPassElement";
        }
        ePassElementType type() override {
            return EK_CUSTOM;
        }

      private:
        std::shared_ptr<CLayerGlass> m_state;
        float                        m_a    = 1.F;
        bool                         m_xray = false;
    };

    // depois do desenho da camada (CGlassLayerCompositeElement). Sem caixa de proposito: nunca e descartado, entao o desvio do quadro
    // feito pelo elemento de antes sempre volta
    class CLayerCompositeElement : public IPassElement {
      public:
        CLayerCompositeElement(std::shared_ptr<CLayerGlass> state, float a) : m_state(std::move(state)), m_a(a) {}
        std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
            if (m_state)
                m_state->compositeAndRestore(ctx, ctx.m_data.pMonitor.lock(), m_a);
            return {};
        }
        bool needsLiveBlur(Render::CRenderContext&) override {
            return false;
        }
        bool needsPrecomputeBlur(Render::CRenderContext&) override {
            return false;
        }
        const char* passName() override {
            return "CMineGlassLayerCompositeElement";
        }
        ePassElementType type() override {
            return EK_CUSTOM;
        }

      private:
        std::shared_ptr<CLayerGlass> m_state;
        float                        m_a = 1.F;
    };

    // ---- o gancho em renderLayer (hkRenderLayer do main.cpp do original) ----
    using renderLayerFn = void (*)(Render::IHyprRenderer*, Render::CRenderContext&, PHLLS, PHLMONITOR, const Time::steady_tp&, bool, bool, bool);

    constexpr auto RENDER_LAYER_SYMBOL =
        "_ZN6Render13IHyprRenderer11renderLayerERNS_14CRenderContextEN9Hyprutils6Memory14CSharedPointerIN7Desktop4View13CLayerSurfaceEEENS5_IN7Monitor8CMonitorEEERKNSt6chrono10time_"
        "pointINSD_3_V212steady_clockENSD_8durationIlSt5ratioILl1ELl1000000000EEEEEEbbb";
    constexpr auto RENDER_LAYER_DEMANGLED =
        "Render::IHyprRenderer::renderLayer(Render::CRenderContext&, Hyprutils::Memory::CSharedPointer<Desktop::View::CLayerSurface>, "
        "Hyprutils::Memory::CSharedPointer<Monitor::CMonitor>, std::chrono::time_point<std::chrono::_V2::steady_clock, "
        "std::chrono::duration<long, std::ratio<1l, 1000000000l> > > const&, bool, bool, bool)";

    // dlsym primeiro (o findFunctionsByName roda o nm no binario); o dladdr recusa um simbolo de mesmo nome de outro objeto
    void* resolveRenderLayer() {
        Dl_info hl{}, sym{};
        void*   addr = dlsym(RTLD_DEFAULT, RENDER_LAYER_SYMBOL);
        if (addr && dladdr(reinterpret_cast<void*>(&HyprlandAPI::findFunctionsByName), &hl) && dladdr(addr, &sym) && sym.dli_fbase == hl.dli_fbase)
            return addr;
        for (const auto& match : HyprlandAPI::findFunctionsByName(PHANDLE, "renderLayer"))
            if (match.demangled == RENDER_LAYER_DEMANGLED)
                return match.address;
        return nullptr;
    }

    // a regra abovelock: travado, cada camada passa duas vezes e o Hyprland so desenha numa
    bool skippedForLock(const PHLLS& ls, bool lockscreen) {
        const bool ABOVE = ls->m_ruleApplicator->aboveLock().valueOrDefault();
        if (lockscreen)
            return !ABOVE;
        return ABOVE && g_pSessionLockManager && g_pSessionLockManager->isSessionLocked();
    }

    std::shared_ptr<CLayerGlass> stateOf(const PHLLS& ls) {
        auto it = L.layers.find(ls.get());
        if (it == L.layers.end() || !it->second->layer())
            it = L.layers.insert_or_assign(ls.get(), std::make_shared<CLayerGlass>(ls)).first;
        return it->second;
    }

    void hkRenderLayer(Render::IHyprRenderer* thisptr, Render::CRenderContext& ctx, PHLLS ls, PHLMONITOR mon, const Time::steady_tp& time, bool popups, bool lockscreen,
                       bool workspaceScene) {
        const auto ORIGINAL = [&] { ((renderLayerFn)L.hook->m_original)(thisptr, ctx, ls, mon, time, popups, lockscreen, workspaceScene); };
        // fotos (fechamento), copias e capturas: o quadro delas nao e o fundo; popups da camada: sem vidro
        if (!ls || !mon || popups || ctx.m_renderingSnapshot || foreign(ctx) || skippedForLock(ls, lockscreen)) {
            ORIGINAL();
            return;
        }
        L.order[ls.get()] = ++L.orderSeq;
        if (!wantedLayer(ls)) {
            // saiu da lista ou o vidro desligou: o estado devolve o desfoque antes deste desenho
            if (const auto IT = L.layers.find(ls.get()); IT != L.layers.end())
                L.layers.erase(IT);
            ORIGINAL();
            return;
        }
        const float ALPHA = ls->alpha().getTotal();
        if (!ls->mapped() || ALPHA < 0.001F) {
            ORIGINAL();
            return;
        }
        const auto STATE = stateOf(ls);
        const bool XRAY  = STATE->xray();
        if (XRAY)
            requestSnapshot(mon);
        // antes do desenho original: o Hyprland le o desfoque da camada (shouldBlur) dentro dele
        STATE->holdBlur(true);
        Render::IHyprRenderer::currentPass(ctx).add(makeUnique<CLayerPreElement>(STATE, ALPHA, XRAY));
        ORIGINAL();
        Render::IHyprRenderer::currentPass(ctx).add(makeUnique<CLayerCompositeElement>(STATE, ALPHA));
        STATE->damageIfMoved();
    }
}

// ---- GlassLayer ----

void GlassLayer::init() {
    void* const ADDR = resolveRenderLayer();
    if (ADDR) {
        L.hook = HyprlandAPI::createFunctionHook(PHANDLE, ADDR, (void*)hkRenderLayer);
        // o createFunctionHook passa mesmo com outro plugin no endereco; so o hook() diz
        if (L.hook && !L.hook->hook()) {
            HyprlandAPI::removeFunctionHook(PHANDLE, L.hook);
            L.hook = nullptr;
        }
    }
    if (!L.hook)
        HyprlandAPI::addNotification(PHANDLE, "[minebars] sem o gancho em renderLayer: o vidro das camadas fica desligado", CHyprColor{1.0, 0.8, 0.2, 1.0}, 5000);

    auto& l = L.listeners;
    l.push_back(Event::bus()->m_events.layer.closed.listen([](PHLLS ls) {
        if (!ls)
            return;
        if (ls->m_layer <= ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM)
            bumpBackground(ls->m_monitor.lock());
        L.layers.erase(ls.get());
        L.order.erase(ls.get());
    }));
    l.push_back(Event::bus()->m_events.layer.opened.listen([](PHLLS ls) {
        if (ls && ls->m_layer <= ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM)
            bumpBackground(ls->m_monitor.lock());
    }));
    // transformacao, escala ou modo: a foto e as amostras nao valem mais
    l.push_back(Event::bus()->m_events.monitor.layoutChanged.listen([] {
        for (const auto& m : State::monitorState()->monitors()) {
            bumpBackground(m);
            if (const auto IT = L.snapshots.find(m->m_id); IT != L.snapshots.end())
                IT->second.valid = CRegion{};
        }
    }));
    l.push_back(Event::bus()->m_events.monitor.removed.listen([](PHLMONITOR m) {
        if (!m)
            return;
        L.snapshots.erase(m->m_id);
        L.temp.erase(m->m_id);
    }));
}

void GlassLayer::exit() {
    L.listeners.clear();
    if (L.hook) {
        HyprlandAPI::removeFunctionHook(PHANDLE, L.hook);
        L.hook = nullptr;
    }
    // os estados devolvem o desfoque das camadas
    L.layers.clear();
    L.order.clear();
    L.snapshots.clear();
    L.temp.clear();
    L.scratchA.reset();
    L.scratchB.reset();
    L.scratchUsers = 0;
    for (auto* s : {&L.contour.seed, &L.contour.edt, &L.contour.smooth, &L.contour.pack}) {
        if (*s)
            (*s)->destroy();
        s->reset();
    }
    L.contourTried = L.contourOk = false;
}

void GlassLayer::invalidate() {
    // um parametro do vidro mudou: cada camada amostra e desfoca de novo
    for (const auto& [ptr, glass] : L.layers) {
        if (!glass)
            continue;
        glass->invalidate();
    }
}

void GlassLayer::refresh() {
    // so o que mudou de lista ou desligou: o estado sai e devolve o desfoque (as que ficam continuam como estao)
    std::erase_if(L.layers, [](const auto& pair) { return !pair.second->layer() || !wantedLayer(pair.second->layer()); });
}

void GlassLayer::stage(const Event::SRenderStageEvent& e) {
    if (!e.context || !e.monitor)
        return;
    auto&      ctx = e.context->get();
    const auto IT  = L.snapshots.find(e.monitor->m_id);
    if (IT == L.snapshots.end())
        return;
    auto& snap = IT->second;
    if (e.stage == RENDER_BEGIN) {
        // aqui, e nao no PRE_WINDOWS (que um cliente de tela cheia sozinho pula): os quadros dele tambem envelhecem a foto
        if (++snap.frames > snap.lastRequest + SNAPSHOT_IDLE_FRAMES) {
            L.snapshots.erase(IT);
            return;
        }
        if (!snap.valid.empty()) {
            CRegion d = ctx.m_data.damage.copy();
            d.intersect(CBox{{}, e.monitor->m_transformedSize});
            snap.valid.subtract(d);
        }
        return;
    }
    if (e.stage != RENDER_PRE_WINDOWS || foreign(ctx) || ctx.m_data.projectionType != Render::RPT_MONITOR)
        return;
    const auto SOURCE = ctx.m_data.currentFB;
    if (!SOURCE || SOURCE->m_size.x <= 0 || SOURCE->m_size.y <= 0)
        return;
    // um segundo PRE_WINDOWS no mesmo quadro (workspace especial) ja tem janelas embaixo
    if (snap.queued == snap.frames)
        return;
    snap.queued = snap.frames;
    // formato tambem: um quadro FP16 numa foto de 8 bits teria faixas
    if (!snapshotMatches(snap.fb, SOURCE)) {
        snap.valid.clear();
        if (!snap.fb)
            snap.fb = g_pHyprRenderer->createFB("minebars-glass-xray");
        snap.fb->alloc(sc<int>(SOURCE->m_size.x), sc<int>(SOURCE->m_size.y), SOURCE->m_drmFormat);
        if (!snap.fb->isAllocated())
            return;
    }
    Render::IHyprRenderer::currentPass(ctx).add(makeUnique<CSnapshotElement>());
}

void GlassLayer::onCommit(const SP<CWLSurfaceResource>& res, const PHLLS& rootLayer, const PHLWINDOW& owner, const CBox& damaged) {
    if (L.layers.empty())
        return;
    for (const auto& [key, st] : L.layers) {
        const auto LS = st->layer();
        if (!LS || !LS->mapped())
            continue;
        // o proprio desenho: o fundo nao mudou, o contorno sim
        if (rootLayer == LS) {
            if (st->holdsContour())
                st->markContentChanged();
            continue;
        }
        // so o que fica abaixo desta camada muda o fundo dela. Com xray, so as camadas de fundo e de baixo (o wallpaper, a area de
        // trabalho); sem, as janelas (abaixo de top e overlay), as camadas de nivel menor e as do mesmo nivel desenhadas antes
        bool below = false;
        if (st->xray())
            below = rootLayer && rootLayer->m_layer <= ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM;
        else if (rootLayer && rootLayer->m_layer != LS->m_layer)
            below = rootLayer->m_layer < LS->m_layer;
        else if (rootLayer) {
            // mesmo nivel: pela ordem do ultimo quadro (sem ela, conta)
            const auto A = L.order.find(rootLayer.get()), B = L.order.find(LS.get());
            below = A == L.order.end() || B == L.order.end() || A->second < B->second;
        } else
            below = owner && LS->m_layer >= ZWLR_LAYER_SHELL_V1_LAYER_TOP;
        if (!below)
            continue;
        auto       box = st->globalBox();
        const auto M   = LS->m_monitor.lock();
        if (!box)
            continue;
        box->expand(Glass::SAMPLE_PADDING_PX / (M ? M->m_scale : 1.F));
        if (box->overlaps(damaged))
            st->markDirty();
    }
}

void GlassLayer::flushDeferred(std::chrono::steady_clock::time_point now) {
    for (const auto& [key, st] : L.layers)
        st->flushDeferred(now);
}
