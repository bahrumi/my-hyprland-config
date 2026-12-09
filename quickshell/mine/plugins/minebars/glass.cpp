// mine: vidro liquido atras das janelas. Portado do hyprglass (https://github.com/hyprnux/hyprglass, commit 5671438): o caminho de
// janela de GlassDecoration.cpp, GlassPassElement.cpp, GlassRenderer.cpp, ShaderManager.cpp, BackgroundDamageObserver.cpp e as partes
// de main.cpp que mantem a cache (impressao da ordem de desenho, geracao da cena), com o preset "pomme" de BuiltInPresets.hpp fixo.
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

#include "glass.hpp"
#include "glassCore.hpp"
#include "glassShaders.hpp"
#include "genie.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/state/FadingOutState.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleApplicator.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <iomanip>
#include <fstream>
#include <string>
#include <cctype>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/protocols/core/Subcompositor.hpp>
#include <hyprland/src/protocols/types/SurfaceRole.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Shader.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>
#include <hyprland/src/event/EventBus.hpp>

#include <GLES3/gl32.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <unordered_map>
#include <unordered_set>

using namespace Render::GL;

// mine: o nucleo do vidro (sem nome antes): glassCore.hpp expoe parte dele ao vidro das camadas
namespace GlassCore {
    // ---- preset "pomme" (BuiltInPresets.hpp do hyprglass) ----
    // desfoque, refracao, reforco nas janelas e linha clara vem das chaves glass_* (o shell regula; ver as funcoes abaixo do preset)
    constexpr int   BLUR_ITERATIONS     = 3;
    constexpr float REFRACTION_FLOW     = 1.0F;
    constexpr float REFRACTION_SPREAD   = 1.0F;
    constexpr float CHROMATIC           = 0.0F;
    constexpr float FRESNEL_STRENGTH    = 0.05F;  // metade do pomme: o contorno chamava mais atencao que o vidro
    constexpr float FRESNEL_TINT        = 0.0F;
    constexpr uint32_t FRESNEL_COLOR    = 0xffffff00;
    constexpr float SPECULAR_STRENGTH   = 0.4F;
    constexpr float SPECULAR_ANGLE      = 0.0F;
    constexpr float BEVEL_SIZE          = 2.5F;
    constexpr float BEVEL_TINT          = 0.8F;   // mais da cor de tras, menos branco
    constexpr float BEVEL_ANGLE         = 315.0F;
    constexpr float BEVEL_SHADOW        = 0.0F;
    constexpr uint32_t BEVEL_COLOR      = 0xffffff00; // o padrao global (o pomme nao muda)
    constexpr float GLASS_OPACITY       = 1.0F;
    constexpr float EDGE_THICKNESS      = 0.024F;
    constexpr float LENS_DISTORTION     = 0.0F;
    constexpr float NOISE_STRENGTH      = 0.0F; // o padrao global
    // mine: os valores que o usuario regula, presos a faixas testadas. Desfoque: acima de 2 o raio passa das 8 amostras do shader
    // e aparecem linhas. Janelas: o corpo refrata mais forte e mais longe que a faixa da barra (1.6 forte e 2.2 longe, o padrao)
    float blurStrength() {
        return std::clamp(sc<float>(g_pGlobalState->config.glassBlur->value()), 0.F, 2.F);
    }
    float refractionStrength() {
        return std::clamp(sc<float>(g_pGlobalState->config.glassRefraction->value()), 0.F, 4.F);
    }
    float bodyRefractionBoost() {
        return std::clamp(sc<float>(g_pGlobalState->config.glassWindowBoost->value()), 1.F, 3.F);
    }
    float bodyBezelBoost() {
        return 2.F * bodyRefractionBoost() - 1.F;
    }
    float bevelStrength() {
        return std::clamp(sc<float>(g_pGlobalState->config.glassRim->value()), 0.F, 1.F);
    }

    struct STone {
        float    brightness, contrast, saturation, vibrancy, vibrancyDarkness, adaptiveDim, adaptiveBoost;
        uint32_t tint; // 0xRRGGBBAA
    };
    constexpr STone DARK  = {1.1F, 0.9F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 0x1a1a1a4a};
    constexpr STone LIGHT = {0.8F, 1.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 0xffffff6a};

    // com desfoque, amostra em meia resolucao (12 px por unidade de forca, na escala da amostra); sem ele, a resolucao cheia (a meia
    // ficava serrilhada na distorcao)
    int downscale() {
        return blurStrength() < 0.05F ? 1 : 2;
    }

    // windows:live_resample_fps do hyprglass
    constexpr auto RESAMPLE_INTERVAL = std::chrono::nanoseconds(1'000'000'000 / 30);

    // ---- shaders ----
#define GLASS_UNIFORMS(X)                                                                                                                                              \
    X(fullSize) X(invFullSize) X(radii) X(texUVOffset) X(texUVScale) X(refractionStrength) X(noiseStrength) X(chromaticAberration) X(fresnelStrength)                    \
        X(specularStrength) X(glassOpacity) X(edgeThickness) X(invBezelWidthPx) X(tintColor) X(tintAlpha) X(lensDistortion) X(lensMaxPx) X(brightness) X(contrast)      \
            X(saturation) X(vibrancy) X(vibrancyDarkness) X(adaptiveDim) X(adaptiveBoost) X(roundingPower) X(invRoundingPower) X(refractionFlow) X(refractionSpread)    \
                X(fresnelTint) X(bevelStrength) X(bevelSize) X(monitorScale) X(fresnelColor) X(fresnelColorAlpha) X(bevelColor) X(bevelColorAlpha) X(bevelTint)        \
                    X(bevelAngle) X(bevelShadow) X(specularAngle) X(maskTex) X(maskUVOffset) X(maskUVScale) X(maskAlphaThreshold) X(maskCoverage)    \
                        X(contourTex) X(contourUVScale) X(contourReferencePx) X(contourReachPx) X(validUV) X(barInsetPx) X(bodyBoost)

    struct SGlassLoc {
#define X(n) GLint n = -1;
        GLASS_UNIFORMS(X)
#undef X
    };

    struct SWatched {
        CHyprSignalListener commit, destroy;
    };

    // um programa do vidro: o das janelas, o de camada (mascara) ou o de camada com contorno
    struct SGlassProgram {
        SP<CShader> shader;
        SGlassLoc   loc;
        bool        tried = false, ok = false;
    };

    struct SState {
        bool                                                tried = false, ok = false;
        SP<CShader>                                         glass, blur;
        SGlassLoc                                           loc;
        SGlassProgram                                       layerProgram, contourProgram, meshProgram;
        GLint                                               meshProj = -1, meshTex = -1;
        GLuint                                              meshVao = 0, meshVbo = 0;
        GLint                                               blurDirection = -1, blurRadius = -1, blurValid = -1;
        SP<Render::IFramebuffer>                            blurTemp;

        std::vector<WP<CMineGlass>>                         decos;
        std::vector<CHyprSignalListener>                    listeners;
        std::unordered_map<WP<CWLSurfaceResource>, SWatched> watched;
        SP<CEventLoopTimer>                                 timer;

        // geracao da cena por monitor: muda quando o que fica atras das janelas pode ter mudado sem commit (ordem, posicao, workspace)
        std::unordered_map<MONITORID, uint64_t>             generation;
        struct SPrint {
            size_t running = 0, last = 0;
        };
        std::unordered_map<MONITORID, SPrint> prints;
        std::unordered_set<const void*>       folded; // janelas ja na impressao deste quadro
        // mine: ordem de desenho do ultimo quadro de cada janela (maior = mais acima): o commit de uma janela acima nao muda o fundo
        std::unordered_map<const void*, uint64_t> order;
        uint64_t                                  orderSeq = 0;
        uint64_t                              frameSerial = 0;
        Render::CRenderPass*                  windowPass  = nullptr; // o passe da janela em RENDER_PRE_WINDOW
        bool                                  seenOn      = false;   // as chaves na ultima conferida
        std::string                           seenTheme;
        std::array<float, 4>                  seenLook = {-1.F, -1.F, -1.F, -1.F};
        // a tinta e a cor da borda vindas da paleta do shell (glass_tint, glass_rim_color); sem elas, o tom fixo de cada tema
        std::optional<uint32_t>               tint, rimColor;
        std::string                           seenTint = "-", seenRim = "-";
        // medicao (glass_debug): comeco de cada quadro por monitor, o anterior e o fim do trabalho da GPU
        std::unordered_map<MONITORID, std::chrono::steady_clock::time_point> dbgPre, dbgLastPre, dbgGpu;
        int                                                                  dbgFrameCommits = 0;   // quadros novos da camada da moldura desde o ultimo quadro
    } S;

    uint64_t generationOf(const PHLMONITOR& m) {
        if (!m)
            return 0;
        const auto IT = S.generation.find(m->m_id);
        return IT == S.generation.end() ? 0 : IT->second;
    }

    void bump(const PHLMONITOR& m) {
        if (m)
            S.generation[m->m_id]++;
    }

    void bumpWindow(const PHLWINDOW& w) {
        if (w)
            bump(w->m_monitor.lock());
    }

    void bumpAll() {
        for (const auto& m : State::monitorState()->monitors())
            bump(m);
    }

    template <typename T, typename... R>
    void fold(size_t& seed, const T& v, const R&... rest) {
        seed ^= std::hash<T>{}(v) + 0x9e3779b9 + (seed << 6) + (seed >> 2);
        if constexpr (sizeof...(rest) > 0)
            fold(seed, rest...);
    }

    void foldVec(size_t& seed, const Vector2D& v) {
        fold(seed, v.x, v.y);
    }

    CMineGlass* glassOf(const PHLWINDOW& w) {
        for (const auto& d : S.decos)
            if (d && d->owner() == w)
                return d.get();
        return nullptr;
    }

    GLuint fbId(const SP<Render::IFramebuffer>& fb) {
        const auto GL = dynamic_cast<CGLFramebuffer*>(fb.get());
        return GL ? GL->getFBID() : 0;
    }

    // um desenho que nao e o quadro do proprio monitor: copia de tela, foto da janela, captura de workspace (RenderGuards.hpp)
    bool darkTheme() {
        return g_pGlobalState->config.glassTheme->value() != "light";
    }

    bool foreign(Render::CRenderContext& ctx) {
        if (ctx.m_renderingCapture || ctx.m_renderingSnapshot)
            return true;
        if (ctx.m_data.mainFB && ctx.m_data.currentFB != ctx.m_data.mainFB)
            return true;
        return ctx.m_data.renderModif.enabled && !ctx.m_data.renderModif.modifs.empty();
    }

    bool compileShaders() {
        if (S.tried)
            return S.ok;
        S.tried = true;
        S.glass = makeShared<CShader>();
        S.blur  = makeShared<CShader>();
        // dynamic: um shader recusado pelo driver devolve false em vez de derrubar o compositor
        if (!S.glass->createProgram(g_pHyprOpenGL->m_shaders->TEXVERTSRC, GlassShaders::GLASS, true) ||
            !S.blur->createProgram(g_pHyprOpenGL->m_shaders->TEXVERTSRC, GlassShaders::BLUR, true)) {
            HyprlandAPI::addNotification(PHANDLE, "[minebars] o shader do vidro nao compilou; o vidro fica desligado ate o plugin recarregar",
                                         CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
            return false;
        }
        const auto P = S.glass->program();
#define X(n) S.loc.n = glGetUniformLocation(P, #n);
        GLASS_UNIFORMS(X)
#undef X
        S.blurDirection = glGetUniformLocation(S.blur->program(), "direction");
        S.blurRadius    = glGetUniformLocation(S.blur->program(), "blurRadius");
        S.blurValid     = glGetUniformLocation(S.blur->program(), "validUV");
        S.ok            = true;
        return true;
    }

    // as variantes de camada, compiladas no primeiro uso (ShaderManager::glassProgram do original); uma que falha nao e tentada de novo
    SGlassProgram* layerProgram(bool contour) {
        auto& prog = contour ? S.contourProgram : S.layerProgram;
        if (prog.tried)
            return prog.ok ? &prog : nullptr;
        prog.tried  = true;
        prog.shader = makeShared<CShader>();
        if (!prog.shader->createProgram(g_pHyprOpenGL->m_shaders->TEXVERTSRC, GlassShaders::variant(GlassShaders::GLASS, true, contour), true)) {
            HyprlandAPI::addNotification(PHANDLE, contour ? "[minebars] o shader do contorno do vidro nao compilou; as camadas ficam com o retangulo" :
                                                            "[minebars] o shader do vidro das camadas nao compilou; as camadas ficam sem vidro",
                                         CHyprColor{1.0, 0.6, 0.2, 1.0}, 8000);
            return nullptr;
        }
        const auto P = prog.shader->program();
#define X(n) prog.loc.n = glGetUniformLocation(P, #n);
        GLASS_UNIFORMS(X)
#undef X
        prog.ok = true;
        return &prog;
    }

    // a malha da lampada magica: vertice proprio (MESH_VERT) e o vidro com MINE_MESH, compilados no primeiro uso
    SGlassProgram* meshProgram() {
        auto& prog = S.meshProgram;
        if (prog.tried)
            return prog.ok ? &prog : nullptr;
        prog.tried  = true;
        prog.shader = makeShared<CShader>();
        std::string frag{GlassShaders::GLASS};
        frag.insert(frag.find('\n', frag.find("#version")) + 1, "#define MINE_MESH 1\n");
        if (!prog.shader->createProgram(GlassShaders::MESH_VERT, frag, true)) {
            HyprlandAPI::addNotification(PHANDLE, "[minebars] o shader do vidro da lampada magica nao compilou; ela fica sem vidro", CHyprColor{1.0, 0.6, 0.2, 1.0},
                                         8000);
            return nullptr;
        }
        const auto P = prog.shader->program();
#define X(n) prog.loc.n = glGetUniformLocation(P, #n);
        GLASS_UNIFORMS(X)
#undef X
        S.meshProj = glGetUniformLocation(P, "proj");
        S.meshTex  = glGetUniformLocation(P, "tex");
        const GLint ATTRS[3] = {glGetAttribLocation(P, "pos"), glGetAttribLocation(P, "texcoord"), glGetAttribLocation(P, "sampleUV")};
        glGenVertexArrays(1, &S.meshVao);
        glGenBuffers(1, &S.meshVbo);
        glBindVertexArray(S.meshVao);
        g_pHyprOpenGL->bindArrayBuffer(S.meshVbo);
        for (int i = 0; i < 3; ++i) {
            if (ATTRS[i] < 0)
                continue;
            glEnableVertexAttribArray(ATTRS[i]);
            glVertexAttribPointer(ATTRS[i], 2, GL_FLOAT, GL_FALSE, 6 * sizeof(float), rc<void*>(sc<uintptr_t>(i * 2 * sizeof(float))));
        }
        glBindVertexArray(0);
        g_pHyprOpenGL->bindArrayBuffer(0);
        prog.ok = true;
        return &prog;
    }

    // o que a barra (e outras decoracoes) reserva em volta da janela, sem a borda do Hyprland: ela tambem reserva espaco (1 px nos quatro
    // lados) e, contada como barra, fazia a "zona da barra" nos quatro lados; o limite com o corpo (que refrata mais) virava uma linha
    // quadrada a ~5 px da borda, sem seguir o canto arredondado
    SBoxExtents barExtents(const PHLWINDOW& w) {
        auto         e = g_pDecorationPositioner->getWindowDecorationReserved(w);
        const double B = w ? w->presentation().borderSize() : 0.0;
        e.topLeft      = {std::max(0.0, e.topLeft.x - B), std::max(0.0, e.topLeft.y - B)};
        e.bottomRight  = {std::max(0.0, e.bottomRight.x - B), std::max(0.0, e.bottomRight.y - B)};
        return e;
    }
    // a zona da barra em cada lado (topo, direita, base, esquerda), medida da beirada do vidro: o espaco reservado inteiro (com a borda,
    // que o vidro tambem cobre) so nos lados que tem barra de verdade; lado so com borda = 0
    std::array<float, 4> barSides(const PHLWINDOW& w) {
        const auto F = g_pDecorationPositioner->getWindowDecorationReserved(w);
        const auto B = barExtents(w);
        return {B.topLeft.y > 0 ? sc<float>(F.topLeft.y) : 0.F, B.bottomRight.x > 0 ? sc<float>(F.bottomRight.x) : 0.F,
                B.bottomRight.y > 0 ? sc<float>(F.bottomRight.y) : 0.F, B.topLeft.x > 0 ? sc<float>(F.topLeft.x) : 0.F};
    }

    // a faixa da barra dentro da caixa do vidro, quando so um lado reserva espaco (in: topo, direita, base, esquerda)
    std::optional<CBox> barStrip(const CBox& box, const std::array<float, 4>& in) {
        int  n = 0;
        CBox s = box;
        if (in[0] > 0) { s = CBox{box.x, box.y, box.w, in[0]}; ++n; }
        if (in[1] > 0) { s = CBox{box.x + box.w - in[1], box.y, in[1], box.h}; ++n; }
        if (in[2] > 0) { s = CBox{box.x, box.y + box.h - in[2], box.w, in[2]}; ++n; }
        if (in[3] > 0) { s = CBox{box.x, box.y, in[3], box.h}; ++n; }
        if (n != 1)
            return std::nullopt;
        return s.round();
    }

    // janela opaca com barra: so a faixa mostra o vidro. A amostra (e o redesenho do fundo que ela pede ao Hyprland) cobre a faixa e o
    // quanto a refracao da borda puxa para dentro dela, nao a janela inteira; mudancas atras do corpo deixam de pedir amostra nova
    std::optional<CBox> stripReach(const CBox& box, const std::array<float, 4>& in, double reach) {
        const auto S = barStrip(box, in);
        if (!S)
            return std::nullopt;
        CBox r = *S;
        if (in[0] > 0)
            r.h += reach;
        else if (in[2] > 0) {
            r.y -= reach;
            r.h += reach;
        } else if (in[3] > 0)
            r.w += reach;
        else {
            r.x -= reach;
            r.w += reach;
        }
        return r.intersection(box);
    }
    // o quanto a refracao da faixa puxa para dentro, em px da caixa
    double stripReachPx() {
        return refractionStrength() * 50.0 + 4.0;
    }

    // uma amostra de parte da caixa: o mapa passa a converter o UV da caixa inteira (o que o shader recebe) para a amostra
    void mapToBox(Glass::SSampleMap& m, const CBox& box) {
        m.uvScale  = {box.w / m.fullWidth, box.h / m.fullHeight};
        m.uvOffset = {(box.x - m.srcX0) / m.fullWidth, (box.y - m.srcY0) / m.fullHeight};
    }

    // ---- GlassRenderer ----
    Glass::SSampleMap sampleMapFor(const CBox& box, const Vector2D& fbSize, int downscale) {
        // so a parte da caixa dentro do quadro tem pixels; o tamanho nao segue a posicao (sem realocar a amostra na borda da tela)
        const auto   bounded = [](double v, double lo, double hi) { return v > lo ? std::min(v, hi) : lo; };
        const double LEFT    = bounded(box.x, 0.0, fbSize.x);
        const double TOP     = bounded(box.y, 0.0, fbSize.y);
        const double RIGHT   = bounded(box.x + box.width, LEFT, fbSize.x);
        const double BOTTOM  = bounded(box.y + box.height, TOP, fbSize.y);
        const double WIDTH   = bounded(box.width, 0.0, fbSize.x);
        const double HEIGHT  = bounded(box.height, 0.0, fbSize.y);
        constexpr int P      = Glass::SAMPLE_PADDING_PX;

        Glass::SSampleMap map;
        map.fullWidth  = sc<int>(WIDTH) + 2 * P;
        map.fullHeight = sc<int>(HEIGHT) + 2 * P;
        map.srcX0      = sc<int>(bounded(box.x, 0.0, fbSize.x - WIDTH)) - P;
        map.srcY0      = sc<int>(bounded(box.y, 0.0, fbSize.y - HEIGHT)) - P;
        map.srcX1      = map.srcX0 + map.fullWidth;
        map.srcY1      = map.srcY0 + map.fullHeight;
        map.readX0     = std::max(map.srcX0, sc<int>(LEFT) - P);
        map.readY0     = std::max(map.srcY0, sc<int>(TOP) - P);
        map.readX1     = std::min(map.srcX1, sc<int>(RIGHT) + P);
        map.readY1     = std::min(map.srcY1, sc<int>(BOTTOM) + P);
        map.width      = std::max(1, map.fullWidth / downscale);
        map.height     = std::max(1, map.fullHeight / downscale);
        map.scaleX     = sc<float>(map.width) / map.fullWidth;
        map.scaleY     = sc<float>(map.height) / map.fullHeight;
        map.uvScale    = {box.width / map.fullWidth, box.height / map.fullHeight};
        map.uvOffset   = {(box.x - map.srcX0) / map.fullWidth, (box.y - map.srcY0) / map.fullHeight};
        return map;
    }

    // todo pixel que a amostra le foi redesenhado neste quadro (fora do dano o quadro ainda tem o quadro anterior, com o proprio vidro)
    bool damageCovers(const CBox& box, const SP<Render::IFramebuffer>& fb, const CRegion& damage) {
        if (!fb)
            return false;
        const double X1 = std::max(box.x, 0.0), Y1 = std::max(box.y, 0.0);
        const double X2 = std::min(box.x + box.w, fb->m_size.x), Y2 = std::min(box.y + box.h, fb->m_size.y);
        if (X2 <= X1 || Y2 <= Y1)
            return true;
        return CRegion(CBox{X1, Y1, X2 - X1, Y2 - Y1}).subtract(damage).empty();
    }

    bool sampleCovered(const CBox& box, const SP<Render::IFramebuffer>& fb, const CRegion& damage) {
        if (!fb)
            return false;
        const auto MAP = sampleMapFor(box, fb->m_size, 1);
        return damageCovers(CBox{sc<double>(MAP.readX0), sc<double>(MAP.readY0), sc<double>(MAP.readX1 - MAP.readX0), sc<double>(MAP.readY1 - MAP.readY0)}, fb, damage);
    }

    void sampleBackground(SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& source, const CBox& box, Glass::SSampleMap& out) {
        const auto MAP = sampleMapFor(box, source->m_size, downscale());
        if (!sample)
            sample = g_pHyprRenderer->createFB("minebars-glass-sample");
        // o formato segue o quadro do monitor (muda com cm/profundidade)
        if (sample->m_size.x != MAP.width || sample->m_size.y != MAP.height || sample->m_drmFormat != source->m_drmFormat)
            sample->alloc(MAP.width, MAP.height, source->m_drmFormat);

        int srcX0 = MAP.readX0, srcX1 = MAP.readX1, srcY0 = MAP.readY0, srcY1 = MAP.readY1;
        const int FBW = sc<int>(source->m_size.x), FBH = sc<int>(source->m_size.y);
        int       dstX0 = sc<int>((srcX0 - MAP.srcX0) * MAP.scaleX), dstY0 = sc<int>((srcY0 - MAP.srcY0) * MAP.scaleY);
        int       dstX1 = MAP.width - sc<int>((MAP.srcX1 - srcX1) * MAP.scaleX);
        int       dstY1 = MAP.height - sc<int>((MAP.srcY1 - srcY1) * MAP.scaleY);
        bool      clamped = dstX0 > 0 || dstY0 > 0 || dstX1 < MAP.width || dstY1 < MAP.height;
        if (srcX0 < 0) {
            dstX0 += sc<int>(-srcX0 * MAP.scaleX);
            srcX0   = 0;
            clamped = true;
        }
        if (srcY0 < 0) {
            dstY0 += sc<int>(-srcY0 * MAP.scaleY);
            srcY0   = 0;
            clamped = true;
        }
        if (srcX1 > FBW) {
            dstX1 -= sc<int>((srcX1 - FBW) * MAP.scaleX);
            srcX1   = FBW;
            clamped = true;
        }
        if (srcY1 > FBH) {
            dstY1 -= sc<int>((srcY1 - FBH) * MAP.scaleY);
            srcY1   = FBH;
            clamped = true;
        }
        out = MAP;
        // a refracao e o desfoque leem so dentro disto: o resto fica preto e virava uma linha escura na borda das camadas
        out.validMin = {(dstX0 + 0.5) / MAP.width, (dstY0 + 0.5) / MAP.height};
        out.validMax = {(dstX1 - 0.5) / MAP.width, (dstY1 - 0.5) / MAP.height};

        // o corte do dano do passe vaza para ca e cortaria a copia
        g_pHyprOpenGL->setCapStatus(GL_SCISSOR_TEST, false);
        if (glIsEnabled(GL_SCISSOR_TEST))
            glDisable(GL_SCISSOR_TEST);
        // perto da borda da tela a copia nao cobre a amostra inteira: o resto sairia com lixo da GPU
        if (clamped) {
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(sample));
            glClearColor(0.0F, 0.0F, 0.0F, 0.0F);
            glClear(GL_COLOR_BUFFER_BIT);
        }
        g_pHyprOpenGL->bindFramebuffer(GL_READ_FRAMEBUFFER, fbId(source));
        g_pHyprOpenGL->bindFramebuffer(GL_DRAW_FRAMEBUFFER, fbId(sample));
        glBlitFramebuffer(srcX0, srcY0, srcX1, srcY1, dstX0, dstY0, dstX1, dstY1, GL_COLOR_BUFFER_BIT, GL_LINEAR);
    }

    // gaussiano em 2 passes (horizontal e vertical) por iteracao, ida e volta com o buffer compartilhado
    void blurBackground(const SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& caller, const Glass::SSampleMap& map) {
        const int W = sc<int>(sample->m_size.x), H = sc<int>(sample->m_size.y);
        if (!S.blurTemp)
            S.blurTemp = g_pHyprRenderer->createFB("minebars-glass-blur");
        if (S.blurTemp->m_size.x != W || S.blurTemp->m_size.y != H || S.blurTemp->m_drmFormat != sample->m_drmFormat)
            S.blurTemp->alloc(W, H, sample->m_drmFormat);
        if (!S.blurTemp->isAllocated() || !S.blurTemp->getTexture() || !sample->getTexture())
            return;

        static constexpr std::array<float, 9> FULLSCREEN = {2.0F, 0.0F, 0.0F, 0.0F, 2.0F, 0.0F, -1.0F, -1.0F, 1.0F};

        g_pHyprRenderer->blend(false);
        if (glIsEnabled(GL_SCISSOR_TEST))
            glDisable(GL_SCISSOR_TEST);
        g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
        if (glIsEnabled(GL_STENCIL_TEST))
            glDisable(GL_STENCIL_TEST);

        auto shader = g_pHyprOpenGL->useShader(S.blur);
        shader->setUniformMatrix3fv(SHADER_PROJ, 1, GL_FALSE, FULLSCREEN);
        shader->setUniformInt(SHADER_TEX, 0);
        glUniform1f(S.blurRadius, blurStrength() * 12.0F / downscale());
        glUniform4f(S.blurValid, map.validMin.x, map.validMin.y, map.validMax.x, map.validMax.y);
        glBindVertexArray(shader->getUniformLocation(SHADER_SHADER_VAO));
        g_pHyprOpenGL->setViewport(0, 0, W, H);
        g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);

        for (int i = 0; i < (blurStrength() < 0.05F ? 0 : BLUR_ITERATIONS); i++) {
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(S.blurTemp));
            sample->getTexture()->bind();
            glUniform2f(S.blurDirection, 1.0F / W, 0.0F);
            glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);

            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(sample));
            S.blurTemp->getTexture()->bind();
            glUniform2f(S.blurDirection, 0.0F, 1.0F / H);
            glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
        }

        // o estado de cada fronteira de elemento do Hyprland
        g_pHyprRenderer->blend(true);
        g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(caller));
        glBindVertexArray(0);
        g_pHyprOpenGL->setViewport(0, 0, sc<int>(caller->m_size.x), sc<int>(caller->m_size.y));
    }

    void color3(GLint loc, uint32_t c) {
        glUniform3f(loc, ((c >> 24) & 0xFF) / 255.0F, ((c >> 16) & 0xFF) / 255.0F, ((c >> 8) & 0xFF) / 255.0F);
    }

    float alphaOf(uint32_t c) {
        return (c & 0xFF) / 255.0F;
    }

    // os uniformes do vidro: a caixa, as camadas (mask) e a malha da lampada magica
    void glassUniforms(const SGlassLoc& L, bool CONTOUR, const SLayerMask* mask, const CBox& box, float alpha, float radius, float roundingPower,
                       const Glass::SSampleMap& map, float monitorScale, bool dark, const std::array<float, 4>* barInset) {
        const auto& T = dark ? DARK : LIGHT;
        // um rounding_power de regra passa do limite [2, 10] do Hyprland; <= 0 e NaN no SDF
        const float POWER  = std::max(roundingPower, 1.0F);
        // com contorno a borda e medida contra um cartao (contourReferencePx), nao contra a camada
        const float MINDIM = CONTOUR ? mask->contourReferencePx : sc<float>(std::min(box.w, box.h));
        glUniform2f(L.fullSize, box.w, box.h);
        glUniform2f(L.invFullSize, 1.0F / box.w, 1.0F / box.h);
        glUniform1f(L.roundingPower, POWER);
        glUniform1f(L.invRoundingPower, 1.0F / POWER);
        glUniform4f(L.radii, radius, radius, radius, radius);
        glUniform1f(L.invBezelWidthPx, 1.0F / std::max(EDGE_THICKNESS * MINDIM, 1e-4F));
        glUniform1f(L.lensMaxPx, LENS_DISTORTION * MINDIM * 0.006F);
        glUniform1f(L.refractionStrength, refractionStrength());
        glUniform1f(L.noiseStrength, NOISE_STRENGTH);
        glUniform1f(L.chromaticAberration, CHROMATIC);
        glUniform1f(L.fresnelStrength, FRESNEL_STRENGTH);
        glUniform1f(L.specularStrength, SPECULAR_STRENGTH);
        glUniform1f(L.specularAngle, SPECULAR_ANGLE);
        glUniform1f(L.glassOpacity, GLASS_OPACITY * alpha);
        glUniform1f(L.edgeThickness, EDGE_THICKNESS);
        glUniform1f(L.lensDistortion, LENS_DISTORTION);
        glUniform1f(L.refractionFlow, REFRACTION_FLOW);
        glUniform1f(L.refractionSpread, REFRACTION_SPREAD);
        glUniform1f(L.fresnelTint, FRESNEL_TINT);
        glUniform1f(L.bevelStrength, bevelStrength());
        glUniform1f(L.bevelSize, BEVEL_SIZE);
        glUniform1f(L.bevelTint, BEVEL_TINT);
        glUniform1f(L.bevelAngle, BEVEL_ANGLE);
        glUniform1f(L.bevelShadow, BEVEL_SHADOW);
        glUniform1f(L.monitorScale, monitorScale);
        const uint32_t RIM = S.rimColor.value_or(BEVEL_COLOR);
        color3(L.fresnelColor, S.rimColor.value_or(FRESNEL_COLOR));
        glUniform1f(L.fresnelColorAlpha, alphaOf(S.rimColor.value_or(FRESNEL_COLOR)));
        color3(L.bevelColor, RIM);
        glUniform1f(L.bevelColorAlpha, alphaOf(RIM));
        glUniform1f(L.brightness, T.brightness);
        glUniform1f(L.contrast, T.contrast);
        glUniform1f(L.saturation, T.saturation);
        glUniform1f(L.vibrancy, T.vibrancy);
        glUniform1f(L.vibrancyDarkness, T.vibrancyDarkness);
        glUniform1f(L.adaptiveDim, T.adaptiveDim);
        glUniform1f(L.adaptiveBoost, T.adaptiveBoost);
        const uint32_t TINT = S.tint.value_or(T.tint);
        color3(L.tintColor, TINT);
        glUniform1f(L.tintAlpha, alphaOf(TINT));
        glUniform2f(L.texUVOffset, map.uvOffset.x, map.uvOffset.y);
        glUniform2f(L.texUVScale, map.uvScale.x, map.uvScale.y);
        glUniform4f(L.validUV, map.validMin.x, map.validMin.y, map.validMax.x, map.validMax.y);
        // janelas: a distorcao do corpo cresce; a faixa das barras (o que a decoracao reserva) fica como era
        const std::array<float, 4> NOBAR = {0.F, 0.F, 0.F, 0.F};
        const auto&                INSET = barInset ? *barInset : NOBAR;
        glUniform4f(L.barInsetPx, INSET[0], INSET[1], INSET[2], INSET[3]);
        glUniform2f(L.bodyBoost, barInset ? bodyRefractionBoost() : 1.F, barInset ? bodyBezelBoost() : 1.F);
        if (mask) {
            glUniform1i(L.maskTex, 1);
            glUniform2f(L.maskUVOffset, mask->uvOffset.x, mask->uvOffset.y);
            glUniform2f(L.maskUVScale, mask->uvScale.x, mask->uvScale.y);
            glUniform1f(L.maskAlphaThreshold, mask->threshold);
            glUniform1f(L.maskCoverage, mask->coverage);
            if (CONTOUR) {
                glUniform1i(L.contourTex, 3);
                glUniform2f(L.contourUVScale, mask->contourUVScale.x, mask->contourUVScale.y);
                glUniform1f(L.contourReferencePx, mask->contourReferencePx);
                glUniform1f(L.contourReachPx, mask->contourReachPx);
            }
        }

    }

    void applyGlass(Render::CRenderContext& ctx, const SP<Render::IFramebuffer>& sample, const SP<Render::IFramebuffer>& target, const CBox& box, float alpha,
                    float radius, float roundingPower, const Glass::SSampleMap& map, float monitorScale, bool dark, const SLayerMask* mask,
                    const std::array<float, 4>* barInset, const CBox* clip) {
        // antes de qualquer ligacao do GL: compilar uma variante religa o VAO
        SGlassProgram* prog = mask ? layerProgram(mask->contourTex != 0) : nullptr;
        if (mask && mask->contourTex && !prog)
            prog = layerProgram(false); // sem o contorno: a camada fica com o retangulo
        if (mask && !prog)
            return;
        const auto& L       = prog ? prog->loc : S.loc;
        const bool  CONTOUR = prog == &S.contourProgram;

        Mat3x3 glMatrix = g_pHyprRenderer->projectBoxToTarget(ctx, box);
        glMatrix.transpose();

        g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(target));
        g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);
        sample->getTexture()->bind();

        // camadas: o desenho delas na unidade 1 e o campo do contorno na 3 (como no original)
        if (mask) {
            g_pHyprOpenGL->setActiveTexture(GL_TEXTURE1);
            glBindTexture(GL_TEXTURE_2D, mask->tex);
            if (CONTOUR) {
                g_pHyprOpenGL->setActiveTexture(GL_TEXTURE3);
                glBindTexture(GL_TEXTURE_2D, mask->contourTex);
            }
            g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);
        }

        auto shader = g_pHyprOpenGL->useShader(prog ? prog->shader : S.glass);
        shader->setUniformMatrix3fv(SHADER_PROJ, 1, GL_FALSE, glMatrix.getMatrix());
        shader->setUniformInt(SHADER_TEX, 0);

        glassUniforms(L, CONTOUR, mask, box, alpha, radius, roundingPower, map, monitorScale, dark, barInset);

        glBindVertexArray(shader->getUniformLocation(SHADER_SHADER_VAO));

        // so o dano chega a tela, e o dano do elemento cobre tudo onde o vidro aparece
        auto DMG = ctx.m_data.damage.copy().intersect(box);
        if (clip)
            DMG.intersect(*clip);
        const CBox EXT = DMG.getExtents();
        g_pHyprOpenGL->scissor(ctx, EXT.w > 0 && EXT.h > 0 ? EXT : (clip ? *clip : box), ctx.m_data.transformDamage);
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
        g_pHyprOpenGL->scissor(ctx, nullptr);
    }

    bool dbgFrames(); // medicao (glass_debug), definida mais abaixo

    // ---- observador de commits (BackgroundDamageObserver.cpp) ----
    constexpr int MAX_TREE_DEPTH = 64;

    // a raiz da arvore da superficie: a janela, a camada ou o popup de cima de uma cadeia de popups de camada
    SP<CWLSurfaceResource> ownerRoot(SP<CWLSurfaceResource> res) {
        for (int depth = 0; res && depth < MAX_TREE_DEPTH; ++depth) {
            const auto ROLE = res->m_role;
            if (ROLE->role() == SURFACE_ROLE_SUBSURFACE) {
                const auto SUB = sc<CSubsurfaceRole*>(ROLE.get())->m_subsurface.lock();
                if (!SUB)
                    return nullptr;
                res = SUB->m_parent.lock();
                continue;
            }
            if (ROLE->role() == SURFACE_ROLE_XDG_SHELL) {
                const auto XDG   = sc<CXDGSurfaceRole*>(ROLE.get())->m_xdgSurface.lock();
                const auto POPUP = XDG ? XDG->m_popup.lock() : nullptr;
                if (!POPUP)
                    return res;
                const auto PARENT = POPUP->m_parent.lock();
                if (!PARENT)
                    return res;
                res = PARENT->m_surface.lock();
                continue;
            }
            return res;
        }
        return nullptr;
    }

    void onCommit(const SP<CWLSurfaceResource>& res) {
        if (!g_pGlobalState->config.glassEnabled->value())
            return;
        // o mesmo bit que o Hyprland testa: commit sem dano nao muda nada atras de ninguem
        if (!res->m_current.updated.bits.damage)
            return;
        const auto WLS = Desktop::View::CWLSurface::fromResource(res);
        if (!WLS)
            return;
        const auto VIEW = WLS->view();
        if (!VIEW || VIEW->type() == Desktop::View::VIEW_TYPE_LOCK_SCREEN)
            return;

        const auto ROOTWLS = Desktop::View::CWLSurface::fromResource(ownerRoot(res));
        const auto ROOT    = ROOTWLS ? ROOTWLS->view() : nullptr;
        const auto LAYER   = ROOT && ROOT->type() == Desktop::View::VIEW_TYPE_LAYER_SURFACE ? Desktop::View::CLayerSurface::fromView(ROOT) : nullptr;

        auto owner = Desktop::View::CWindow::fromView(VIEW);
        if (!owner && ROOT)
            owner = Desktop::View::CWindow::fromView(ROOT);
        // janela que nao aparece nao desenha nada
        if (owner) {
            if (!owner->mapped())
                return;
            if (VIEW->type() == Desktop::View::VIEW_TYPE_WINDOW && owner->isHidden())
                return;
            if (owner->m_workspace && !owner->m_workspace->visible())
                return;
        }

        const auto BOX = WLS->getSurfaceBoxGlobal();
        if (!BOX)
            return;
        CRegion damage = WLS->computeDamage(BOX);
        if (const auto W = Desktop::View::CWindow::fromView(VIEW); W && W->backend().isX11() && W->backend().surfaceScale() != 1.F)
            damage.scale(1.0 / W->backend().surfaceScale());
        if (damage.empty())
            damage = CRegion(CBox{0.0, 0.0, BOX->w, BOX->h});
        damage.translate(BOX->pos());
        const CBox DAMAGED = damage.getExtents();

        if (LAYER && LAYER->m_namespace == "mine-frame" && dbgFrames())
            ++S.dbgFrameCommits;
        GlassLayer::onCommit(res, LAYER, owner, DAMAGED);
        // mine: camadas de cima (top e overlay) sao desenhadas sobre todas as janelas: nada delas fica atras de um vidro de janela
        if (LAYER && LAYER->m_layer >= 2)
            return;

        const auto ABOVE = owner ? S.order.find(owner.get()) : S.order.end();
        for (const auto& d : S.decos) {
            if (!d)
                continue;
            const auto W = d->owner();
            // o que a propria janela desenha (popups e subsuperficies tambem) fica sobre o vidro, nao atras
            if (!W || W == owner)
                continue;
            // mine: janela desenhada depois desta no ultimo quadro fica por cima dela
            if (ABOVE != S.order.end())
                if (const auto MINE = S.order.find(W.get()); MINE != S.order.end() && ABOVE->second > MINE->second)
                    continue;
            const auto M = W->m_monitor.lock();
            CBox       padded = W->getWindowMainSurfaceBox();
            const auto EXT    = g_pDecorationPositioner->getWindowDecorationReserved(W);
            padded = CBox{padded.x - EXT.topLeft.x, padded.y - EXT.topLeft.y, padded.w + EXT.topLeft.x + EXT.bottomRight.x, padded.h + EXT.topLeft.y + EXT.bottomRight.y};
            const float SCALE = M && M->m_scale > 0 ? M->m_scale : 1.F;
            if (W->presentation().opaque()) {
                if (const auto R = stripReach(padded, barSides(W), stripReachPx() / SCALE))
                    padded = *R;
            }
            padded.translate(W->presentation().floatingOffset()).expand(Glass::SAMPLE_PADDING_PX / SCALE);
            if (padded.overlaps(DAMAGED))
                d->markDirty();
        }
    }

    void watch(const SP<CWLSurfaceResource>& res) {
        if (!res)
            return;
        const WP<CWLSurfaceResource> KEY = res;
        if (S.watched.contains(KEY))
            return;
        const auto WLS = Desktop::View::CWLSurface::fromResource(res);
        if (!WLS)
            return;
        auto& e  = S.watched[KEY];
        e.commit = res->m_events.commit.listen([KEY] {
            if (const auto R = KEY.lock())
                onCommit(R);
        });
        // apagar de dentro do sinal e seguro: quem emite segura uma referencia forte
        e.destroy = WLS->m_events.destroy.listen([KEY] { S.watched.erase(KEY); });
    }

    void flushDeferred() {
        const auto NOW = std::chrono::steady_clock::now();
        for (const auto& d : S.decos)
            if (d)
                d->flushDeferred(NOW);
        GlassLayer::flushDeferred(NOW);
    }

    void deferResample(std::chrono::steady_clock::time_point deadline) {
        if (!g_pEventLoopManager)
            return;
        const auto DELAY = std::max(deadline - std::chrono::steady_clock::now(), std::chrono::steady_clock::duration::zero());
        if (!S.timer) {
            S.timer = makeShared<CEventLoopTimer>(DELAY, [](SP<CEventLoopTimer>, void*) { flushDeferred(); }, nullptr);
            g_pEventLoopManager->addTimer(S.timer);
            return;
        }
        if (S.timer->armed() && S.timer->leftUs() <= std::chrono::duration_cast<std::chrono::microseconds>(DELAY).count())
            return;
        S.timer->updateTimeout(DELAY);
    }

    // ---- impressao da ordem de desenho: janelas que andam, aparecem ou somem mudam o fundo das outras sem commit ----
    void foldFadeouts(const PHLMONITOR& m, size_t& seed) {
        for (const auto& f : Desktop::fadingOutState()->fadeouts()) {
            if (!f || f->monitor() != m)
                continue;
            const auto B = f->renderBox();
            fold(seed, (const void*)f.get(), f->alpha(), B.x, B.y, B.w, B.h);
        }
    }

    void foldWindow(Render::CRenderContext& ctx) {
        // com o vidro desligado, nada a manter (ao ligar, a impressao muda uma vez e todos amostram)
        if (!g_pGlobalState->config.glassEnabled->value() || foreign(ctx) || ctx.m_data.projectionType != Render::RPT_MONITOR)
            return;
        const auto W = ctx.m_data.currentWindow.lock();
        const auto M = ctx.m_data.pMonitor.lock();
        if (!W || !M || !S.folded.insert(W.get()).second)
            return;
        S.order[W.get()] = ++S.orderSeq;
        const auto WS     = W->m_workspace;
        const auto OFFSET = WS && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED) ? WS->m_renderOffset->value() : Vector2D();
        auto&      seed   = S.prints[M->m_id].running;
        fold(seed, (const void*)W.get(), W->presentation().alphaValue(Desktop::View::WINDOW_ALPHA_FADE), W->presentation().alphaValue(Desktop::View::WINDOW_ALPHA_ACTIVE),
             sc<int>(Fullscreen::controller()->getFullscreenModes(W).internal));
        foldVec(seed, W->positionAnimation()->value());
        foldVec(seed, W->sizeAnimation()->value());
        foldVec(seed, OFFSET);
    }

    bool dbgFrames() {
        return g_pGlobalState->config.glassDebug && g_pGlobalState->config.glassDebug->value() > 0;
    }
    // uma linha por quadro: monitor, intervalo desde o quadro anterior, quadro inteiro e ate a GPU acabar (ms)
    void dbgLog(MONITORID id) {
        static std::ofstream f(std::string(getenv("HOME")) + "/.local/state/quickshell-mine/glass-frames.log", std::ios::app);
        const auto NOW = std::chrono::steady_clock::now();
        const auto ms  = [](auto a, auto b) { return std::chrono::duration<double, std::milli>(b - a).count(); };
        const auto PRE = S.dbgPre[id];
        const auto LP  = S.dbgLastPre.contains(id) ? S.dbgLastPre[id] : PRE;
        f << std::fixed << std::setprecision(2) << id << " " << ms(LP, PRE) << " " << ms(PRE, NOW) << " " << ms(PRE, S.dbgGpu[id]) << " " << S.dbgFrameCommits << "\n";
        S.dbgFrameCommits = 0;
        f.flush();
        S.dbgLastPre[id] = PRE;
    }

    void onStage(const Event::SRenderStageEvent& e) {
        if (e.monitor && dbgFrames()) {
            if (e.stage == RENDER_PRE)
                S.dbgPre[e.monitor->m_id] = std::chrono::steady_clock::now();
            else if (e.stage == RENDER_LAST_MOMENT) {
                glFinish();   // so medindo: o trabalho da GPU deste quadro entra no tempo
                S.dbgGpu[e.monitor->m_id] = std::chrono::steady_clock::now();
            } else if (e.stage == RENDER_POST)
                dbgLog(e.monitor->m_id);
        }
        switch (e.stage) {
            case RENDER_BEGIN:
                GlassLayer::stage(e);
                ++S.frameSerial;
                S.windowPass = nullptr;
                S.folded.clear();
                if (e.monitor) {
                    auto& p   = S.prints[e.monitor->m_id];
                    p.running = 0;
                    foldFadeouts(e.monitor, p.running);
                }
                break;
            case RENDER_PRE_WINDOW:
                if (e.context) {
                    // antes de qualquer saida: o vidro de uma janela deformada vai para este passe, nao para o redirecionado (vazio)
                    S.windowPass = &Render::IHyprRenderer::currentPass(e.context->get());
                    foldWindow(e.context->get());
                }
                break;
            case RENDER_POST_WINDOW: S.windowPass = nullptr; break;
            case RENDER_PRE_WINDOWS: GlassLayer::stage(e); break;
            // antes do passe rodar: uma mudanca aqui ja vale para as amostras deste quadro
            case RENDER_LAST_MOMENT:
                if (e.monitor) {
                    auto& p = S.prints[e.monitor->m_id];
                    if (p.running != p.last) {
                        bump(e.monitor);
                        p.last = p.running;
                    }
                }
                break;
            case RENDER_POST: S.windowPass = nullptr; break;
            default: break;
        }
    }

    // "rrggbbaa" (ou "rrggbb", com # ou 0x na frente) -> 0xRRGGBBAA; vazio ou invalido = sem valor
    std::optional<uint32_t> hexColor(std::string s) {
        if (s.starts_with("#"))
            s.erase(0, 1);
        else if (s.starts_with("0x") || s.starts_with("0X"))
            s.erase(0, 2);
        if (s.size() == 6)
            s += "ff";
        if (s.size() != 8 || !std::ranges::all_of(s, [](char c) { return std::isxdigit(sc<unsigned char>(c)); }))
            return std::nullopt;
        return sc<uint32_t>(std::stoul(s, nullptr, 16));
    }

    // o hyprctl eval nao recarrega a config: as chaves do vidro sao conferidas a cada refresh de propriedades. Janelas em outros
    // workspaces tambem largam o no_blur ao desligar
    void configChanged(bool force) {
        // as camadas conferem as proprias chaves (glass_layers tambem)
        GlassLayer::refresh();
        const bool        ON    = g_pGlobalState->config.glassEnabled->value();
        const std::string THEME = g_pGlobalState->config.glassTheme->value();
        const std::array<float, 4> LOOK = {blurStrength(), refractionStrength(), bodyRefractionBoost(), bevelStrength()};
        // o desfoque fica guardado na amostra de cada janela e camada: um valor novo pede outra amostra em todas
        if (LOOK != S.seenLook) {
            S.seenLook = LOOK;
            bumpAll();
            GlassLayer::invalidate();
            force = true;
        }
        // a tinta vai no passe final (nao na amostra): basta redesenhar
        const std::string TINT = g_pGlobalState->config.glassTint->value(), RIM = g_pGlobalState->config.glassRimColor->value();
        if (TINT != S.seenTint || RIM != S.seenRim) {
            S.seenTint = TINT;
            S.seenRim  = RIM;
            S.tint     = hexColor(TINT);
            S.rimColor = hexColor(RIM);
            GlassLayer::invalidate();
            force = true;
        }
        if (!force && ON == S.seenOn && THEME == S.seenTheme)
            return;
        S.seenOn    = ON;
        S.seenTheme = THEME;
        for (const auto& d : S.decos)
            if (d)
                d->refresh();
    }

    bool anyWorkspaceAnimating(const PHLMONITOR& m) {
        for (const auto& ws : State::workspaceState()->workspaces()) {
            if (ws->m_monitor != m)
                continue;
            if (ws->m_renderOffset->isBeingAnimated() || ws->m_alpha->isBeingAnimated())
                return true;
        }
        return false;
    }
}

using namespace GlassCore;

// ---- Glass ----

bool Glass::wanted(PHLWINDOW w) {
    if (!g_pGlobalState->config.glassEnabled->value() || !validMapped(w))
        return false;
    if (w->m_ruleApplicator && w->m_ruleApplicator->m_tagKeeper.isTagged("mine_noglass"))
        return false;
    // nada atras de uma janela opaca aparece (skip_opaque_windows do hyprglass); com barra, o vidro fica so na faixa dela (renderPass
    // recorta). Sem isso, a barra trocava o vidro pelo desfoque assim que a janela terminava de aparecer (opaca so com alfa 1)
    if (w->presentation().opaque()) {
        const auto EXT = barExtents(w);
        if (EXT.topLeft.x <= 0 && EXT.topLeft.y <= 0 && EXT.bottomRight.x <= 0 && EXT.bottomRight.y <= 0)
            return false;
    }
    return Fullscreen::controller()->getFullscreenModes(w).internal != Fullscreen::FSMODE_FULLSCREEN;
}

void Glass::init() {
    GlassLayer::init();
    auto& l = S.listeners;
    l.push_back(Event::bus()->m_events.render.stage.listen([](Event::SRenderStageEvent e) { onStage(e); }));
    l.push_back(Event::bus()->m_events.window.open.listen([](PHLWINDOW w) {
        bumpWindow(w);
        // a superficie de uma janela XWayland so fica associada no mapeamento
        if (w && w->wlSurface())
            watch(w->wlSurface()->resource());
    }));
    l.push_back(Event::bus()->m_events.window.close.listen([](PHLWINDOW w) {
        bumpWindow(w);
        if (w)
            S.order.erase(w.get());
    }));
    l.push_back(Event::bus()->m_events.window.active.listen([](PHLWINDOW w, Desktop::eFocusReason) { bumpWindow(w); }));
    l.push_back(Event::bus()->m_events.window.moveToWorkspace.listen([](PHLWINDOW w, PHLWORKSPACE) { bumpWindow(w); }));
    l.push_back(Event::bus()->m_events.window.fullscreen.listen([](PHLWINDOW w) {
        bumpWindow(w);
        if (const auto G = glassOf(w))
            G->refresh();
    }));
    // a tag mine_noglass
    l.push_back(Event::bus()->m_events.window.updateRules.listen([](PHLWINDOW w) {
        if (const auto G = glassOf(w))
            G->refresh();
    }));
    l.push_back(Event::bus()->m_events.workspace.active.listen([](PHLWORKSPACE ws) {
        if (ws)
            bump(ws->m_monitor.lock());
    }));
    l.push_back(Event::bus()->m_events.layer.opened.listen([](PHLLS ls) {
        if (ls)
            bump(ls->m_monitor.lock());
    }));
    l.push_back(Event::bus()->m_events.layer.closed.listen([](PHLLS ls) {
        if (ls)
            bump(ls->m_monitor.lock());
    }));
    // transformacao, escala ou modo: os pixels atras de caixas iguais mudaram
    l.push_back(Event::bus()->m_events.monitor.layoutChanged.listen([] { bumpAll(); }));
    l.push_back(Event::bus()->m_events.config.reloaded.listen([] { configChanged(true); }));
    l.push_back(Event::bus()->m_events.config.props_refreshed.listen([](bool) { configChanged(false); }));
    // janelas, camadas, popups e subsuperficies
    l.push_back(Event::bus()->m_events.view.create.listen([](PHLVIEW v) {
        if (v)
            watch(v->resource());
    }));
    if (PROTO::compositor)
        PROTO::compositor->forEachSurface([](SP<CWLSurfaceResource> res) {
            const auto WLS = Desktop::View::CWLSurface::fromResource(res);
            if (WLS && WLS->view())
                watch(res);
        });
}

void Glass::attach(PHLWINDOW w) {
    if (!w || glassOf(w))
        return;
    auto deco    = makeShared<CMineGlass>(w);
    deco->m_self = deco;
    S.decos.emplace_back(deco);
    HyprlandAPI::addWindowDecoration(PHANDLE, w, deco);
}

void Glass::exit() {
    // antes dos shaders: os estados das camadas devolvem o desfoque e soltam os buffers
    GlassLayer::exit();
    S.listeners.clear();
    S.watched.clear();
    if (S.timer) {
        S.timer->cancel();
        if (g_pEventLoopManager)
            g_pEventLoopManager->removeTimer(S.timer);
        S.timer.reset();
    }
    S.windowPass = nullptr;
    S.order.clear();
    if (S.glass)
        S.glass->destroy();
    if (S.blur)
        S.blur->destroy();
    if (S.meshVao)
        glDeleteVertexArrays(1, &S.meshVao);
    if (S.meshVbo)
        glDeleteBuffers(1, &S.meshVbo);
    S.meshVao = S.meshVbo = 0;
    for (auto* prog : {&S.layerProgram, &S.contourProgram, &S.meshProgram}) {
        if (prog->shader)
            prog->shader->destroy();
        *prog = {};
    }
    S.glass.reset();
    S.blur.reset();
    S.blurTemp.reset();
    S.tried = S.ok = false;
}

// ---- CMineGlass ----

CMineGlass::CMineGlass(PHLWINDOW w) : IHyprWindowDecoration(w), m_window(w) {
    ;
}

CMineGlass::~CMineGlass() {
    std::erase_if(S.decos, [this](const auto& d) { return !d || d.get() == this; });
    syncNoBlur(false);
}

PHLWINDOW CMineGlass::owner() const {
    return m_window.lock();
}

// o vidro substitui o desfoque do Hyprland nesta janela: com ele, a translucidez da janela seria composta sobre a copia de desfoque
// feita antes das decoracoes (blur:new_optimizations), e o vidro sumiria
void CMineGlass::syncNoBlur(bool on) {
    const auto W = m_window.lock();
    if (!W || !W->m_ruleApplicator)
        return;
    if (on) {
        // uma troca de tela cheia reaplica as regras e pode tirar o nosso valor
        if (m_noBlur && W->m_ruleApplicator->noBlur().valueOrDefault())
            return;
        W->m_ruleApplicator->noBlur().set(true, Desktop::Types::PRIORITY_SET_PROP);
        m_noBlur = true;
        damageEntire();
    } else if (m_noBlur) {
        W->m_ruleApplicator->noBlur().unset(Desktop::Types::PRIORITY_SET_PROP);
        m_noBlur = false;
        damageEntire();
    }
}

void CMineGlass::refresh() {
    const auto W = m_window.lock();
    syncNoBlur(W && Glass::wanted(W));
    m_dirty = true;
    damageEntire();
}

SDecorationPositioningInfo CMineGlass::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.priority       = 10000;
    info.policy         = DECORATION_POSITION_ABSOLUTE;
    info.desiredExtents = {{0, 0}, {0, 0}};
    return info;
}

void CMineGlass::onPositioningReply(const SDecorationPositioningReply&) {
    ;
}

eDecorationType CMineGlass::getDecorationType() {
    return DECORATION_CUSTOM;
}

eDecorationLayer CMineGlass::getDecorationLayer() {
    return DECORATION_LAYER_BOTTOM; // antes da barra (UNDER) e do conteudo
}

uint64_t CMineGlass::getDecorationFlags() {
    return DECORATION_NON_SOLID;
}

std::string CMineGlass::getDisplayName() {
    return "MineGlass";
}

// o que as decoracoes (a barra) reservam em volta da janela, em px do monitor: topo, direita, base, esquerda
static std::array<float, 4> barInsetOf(const PHLWINDOW& w, float scale) {
    const auto IN = barSides(w);
    return {IN[0] * scale, IN[1] * scale, IN[2] * scale, IN[3] * scale};
}

std::optional<CBox> CMineGlass::glassBox(PHLMONITOR monitor) const {
    const auto W = m_window.lock();
    if (!W || !monitor)
        return std::nullopt;
    const auto WS     = W->m_workspace;
    const auto OFFSET = WS && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED) ? WS->m_renderOffset->value() : Vector2D();
    // a barra (e o que mais reservar espaco, a borda tambem) fica fora da caixa da janela; o vidro passa por baixo dela
    const auto EXT = g_pDecorationPositioner->getWindowDecorationReserved(W);
    CBox       box = W->getWindowMainSurfaceBox();
    box            = CBox{box.x - EXT.topLeft.x, box.y - EXT.topLeft.y, box.w + EXT.topLeft.x + EXT.bottomRight.x, box.h + EXT.topLeft.y + EXT.bottomRight.y};
    box.translate(OFFSET).translate(-monitor->m_position + W->presentation().floatingOffset()).scale(monitor->m_scale).round();
    if (!std::isfinite(box.x) || !std::isfinite(box.y) || !std::isfinite(box.w) || !std::isfinite(box.h))
        return std::nullopt;
    return box;
}

std::optional<CBox> CMineGlass::sampleBox(PHLMONITOR monitor) const {
    const auto GB = glassBox(monitor);
    const auto W  = m_window.lock();
    if (!GB || !W || !monitor || !W->presentation().opaque())
        return GB;
    if (const auto R = stripReach(*GB, barInsetOf(W, monitor->m_scale), stripReachPx()))
        return R;
    return GB;
}

void CMineGlass::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation&) {
    const auto W  = m_window.lock();
    const bool ON = W && Glass::wanted(W);
    syncNoBlur(ON);
    if (!ON || !monitor)
        return;
    // a foto do fechamento (makeSnapshotFB, tirada com a janela ainda mapeada, do tamanho do monitor e com a janela no lugar dela): o
    // Hyprland anima a janela saindo a partir dela, entao o vidro vai nela, congelado com a amostra guardada (ali nao ha fundo). A
    // foto de workspace do compartilhamento de tela (m_renderingCapture) fica sem
    if (ctx.m_renderingSnapshot && !ctx.m_renderingCapture) {
        if (m_hasCache && m_sample)
            Render::IHyprRenderer::currentPass(ctx).add(makeUnique<CMineGlassPassElement>(CMineGlassPassElement::SData{.deco = m_self, .a = a, .frozen = true}));
        return;
    }
    if (foreign(ctx))
        return;
    // a lampada magica encolhe a janela ate a dock: o proprio transformador desenha o vidro na malha, com o fundo de verdade
    // (Glass::meshGlass). Aqui, no passe redirecionado (o quadro que ele deforma), nada: a amostra iria junto com a janela
    if (Genie::active(W))
        return;

    CMineGlassPassElement::SData data{m_self, a};
    // so o quadro do proprio monitor tem copias repetidas da janela (flutuante sobre tela cheia): so a ultima desenha
    if (ctx.m_data.projectionType == Render::RPT_MONITOR) {
        if (m_frameSerial != S.frameSerial) {
            m_frameSerial = S.frameSerial;
            m_queueIndex  = 0;
        } else
            ++m_queueIndex;
        data.frameSerial = m_frameSerial;
        data.queueIndex  = m_queueIndex;
    }
    // o passe de RENDER_PRE_WINDOW: deformada (gelatina), a janela e desenhada num buffer limpo, sem fundo para amostrar
    (S.windowPass ? *S.windowPass : Render::IHyprRenderer::currentPass(ctx)).add(makeUnique<CMineGlassPassElement>(data));

    // um deslize de workspace move a cena sem mudar a janela, e o dano dele nao tem a nossa folga
    if (W->m_workspace && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED) && W->m_workspace->m_renderOffset->isBeingAnimated())
        damageEntire();
}

void CMineGlass::markDirty() {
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
    // a folga inteira: fora do dano o quadro ainda tem o vidro anterior, que nao pode ser amostrado
    damageEntire();
}

void CMineGlass::flushDeferred(std::chrono::steady_clock::time_point now) {
    if (!m_deferredAt)
        return;
    if (now < *m_deferredAt) {
        deferResample(*m_deferredAt);
        return;
    }
    m_deferredAt.reset();
    markDirty();
}

bool CMineGlass::wantsResample(Render::CRenderContext& ctx, PHLMONITOR monitor, const CBox& box) const {
    if (!m_hasCache || !monitor || monitor->m_id != m_cacheMonitor || generationOf(monitor) != m_cacheGen || m_dirty)
        return true;
    const auto W = m_window.lock();
    if (!W)
        return true;
    // a propria animacao de posicao e tamanho: o updateWindow so avisa no comeco
    if (W->positionAnimation()->isBeingAnimated() || W->sizeAnimation()->isBeingAnimated())
        return true;
    if (anyWorkspaceAnimating(monitor))
        return true;
    const auto SOURCE = ctx.m_data.currentFB;
    if (!m_sample || !SOURCE)
        return true;
    // a caixa mudou (o tamanho do buffer da amostra diz) ou o formato do quadro mudou
    const auto REQ = sampleMapFor(box, SOURCE->m_size, downscale());
    if (m_sample->m_size.x != REQ.width || m_sample->m_size.y != REQ.height || m_sample->m_drmFormat != SOURCE->m_drmFormat)
        return true;
    return REQ.srcX0 != m_map.srcX0 || REQ.srcY0 != m_map.srcY0;
}

void CMineGlass::renderPass(Render::CRenderContext& ctx, PHLMONITOR monitor, float) {
    if (!monitor || foreign(ctx) || !compileShaders())
        return;
    const auto W      = m_window.lock();
    const auto SOURCE = ctx.m_data.currentFB;
    if (!W || !SOURCE)
        return;
    const auto OPT = glassBox(monitor);
    if (!OPT || OPT->w < 1 || OPT->h < 1)
        return;
    const CBox BOX = *OPT;

    // o esmaecer (abrir, fechar, workspace) vale para o vidro; a opacidade de ativa/inativa e as regras de opacidade nao: elas deixam
    // a janela mais transparente, mostrando mais vidro
    float alpha = W->presentation().alpha().getTotalWithout(Desktop::View::WINDOW_ALPHA_ACTIVE);
    if (const auto WS = W->m_workspace; WS && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED))
        alpha *= WS->m_alpha->value();

    const CBox SB = sampleBox(monitor).value_or(BOX);
    if (wantsResample(ctx, monitor, SB)) {
        if (sampleCovered(SB, SOURCE, ctx.m_data.damage)) {
            sampleBackground(m_sample, SOURCE, SB, m_map);
            blurBackground(m_sample, SOURCE, m_map);
            m_sampleStrip  = SB.w < BOX.w || SB.h < BOX.h;
            m_hasCache     = true;
            m_cacheMonitor = monitor->m_id;
            m_cacheGen     = generationOf(monitor);
            m_dirty        = false;
        } else {
            // o quadro ainda nao redesenhou a folga inteira: pede o dano dela e, por ora, usa a amostra velha
            damageEntire();
            if (!m_hasCache)
                return;
        }
    }

    // a amostra pode ser so da faixa: o shader recebe o UV da caixa inteira
    mapToBox(m_map, BOX);
    const float RADIUS = Fullscreen::controller()->getFullscreenModes(W).internal == Fullscreen::FSMODE_FULLSCREEN ? 0.F : W->presentation().rounding() * monitor->m_scale;
    const auto INSET = barInsetOf(W, monitor->m_scale);
    // janela opaca: o corpo esconde o vidro, so a faixa da barra aparece (varias faixas: a caixa inteira)
    std::optional<CBox> clip;
    if (W->presentation().opaque()) {
        clip = barStrip(BOX, INSET);
        if (clip && ctx.m_data.damage.copy().intersect(*clip).empty())
            return;
    }
    applyGlass(ctx, m_sample, SOURCE, BOX, alpha, RADIUS, W->presentation().roundingPower(), m_map, monitor->m_scale,
               g_pGlobalState->config.glassTheme->value() != "light", nullptr, &INSET, clip ? &*clip : nullptr);
}

// tambem a foto do fechamento: um buffer do tamanho do monitor, sem translacao (renderModif vazio), a caixa vale como esta.
// O quadro de trabalho da janela deformada (drawTransformedWindow do Hyprland) usa os pixels do monitor transladados pela origem dele
// (um RMOD_TYPE_TRANSLATE no renderModif, a mesma escala, projecao de exportacao do tamanho do quadro): a caixa do monitor passa pelo
// renderModif como as superficies da janela, e o mapa da amostra, relativo a caixa, continua valendo. Nada e amostrado: o quadro
// comeca limpo, sem fundo
void CMineGlass::renderFrozen(Render::CRenderContext& ctx, PHLMONITOR monitor) {
    if (!monitor || !m_hasCache || !m_sample || !m_sample->getTexture() || !compileShaders())
        return;
    const auto W      = m_window.lock();
    const auto TARGET = ctx.m_data.currentFB;
    if (!W || !TARGET)
        return;
    const auto OPT = glassBox(monitor);
    if (!OPT || OPT->w < 1 || OPT->h < 1)
        return;
    CBox box = *OPT;
    ctx.m_data.renderModif.applyToBox(box);

    float alpha = W->presentation().alpha().getTotalWithout(Desktop::View::WINDOW_ALPHA_ACTIVE);
    if (const auto WS = W->m_workspace; WS && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED))
        alpha *= WS->m_alpha->value();
    const auto INSET = barInsetOf(W, monitor->m_scale);
    // amostra so da faixa (janela opaca): o vidro so nela; fora dela a amostra nao tem o fundo
    std::optional<CBox> clip;
    if (m_sampleStrip)
        clip = barStrip(box, INSET);
    applyGlass(ctx, m_sample, TARGET, box, alpha, W->presentation().rounding() * monitor->m_scale, W->presentation().roundingPower(), m_map, monitor->m_scale,
               g_pGlobalState->config.glassTheme->value() != "light", nullptr, &INSET, clip ? &*clip : nullptr);
}

// a malha da lampada magica: o fundo sob a caixa de saida inteira (o quadro principal ja tem tudo que esta atras da janela), desfocado,
// e o vidro desenhado nos triangulos da malha. Cada ponto le a amostra onde ele esta na tela e calcula a borda na caixa do vidro de onde
// veio: o wallpaper fica parado e so a forma do vidro anda e deforma
void CMineGlass::renderMesh(Render::CRenderContext& ctx, PHLMONITOR monitor, const SP<Render::IFramebuffer>& target, const CBox& outBox, const CBox& localBox,
                            const std::vector<Glass::SMeshVertex>& verts, float alpha) {
    const auto W      = m_window.lock();
    const auto SOURCE = ctx.m_data.mainFB;
    if (!W || !monitor || !target || !SOURCE || verts.empty() || outBox.w < 1 || outBox.h < 1 || !compileShaders())
        return;
    auto* prog = meshProgram(); // antes de qualquer ligacao do GL: compilar religa o VAO
    if (!prog)
        return;
    const auto GB = glassBox(monitor);
    if (!GB || GB->w < 1 || GB->h < 1)
        return;

    sampleBackground(m_meshSample, SOURCE, outBox, m_meshMap);
    blurBackground(m_meshSample, target, m_meshMap); // termina com target ligado, viewport dele e blend ligado
    if (!m_meshSample || !m_meshSample->getTexture())
        return;

    const auto&        M = m_meshMap;
    std::vector<float> data;
    data.reserve(verts.size() * 6);
    for (const auto& v : verts) {
        data.push_back(v.x);
        data.push_back(v.y);
        data.push_back(sc<float>((v.gx - GB->x) / GB->w));
        data.push_back(sc<float>((v.gy - GB->y) / GB->h));
        data.push_back(sc<float>(v.x * M.uvScale.x + M.uvOffset.x));
        data.push_back(sc<float>(v.y * M.uvScale.y + M.uvOffset.y));
    }

    Mat3x3 glMatrix = g_pHyprRenderer->projectBoxToTarget(ctx, localBox);
    glMatrix.transpose();
    g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, fbId(target));
    g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);
    m_meshSample->getTexture()->bind();
    auto shader = g_pHyprOpenGL->useShader(prog->shader);
    glUniformMatrix3fv(S.meshProj, 1, GL_FALSE, glMatrix.getMatrix().data());
    glUniform1i(S.meshTex, 0);
    const auto INSET = barInsetOf(W, monitor->m_scale);
    glassUniforms(prog->loc, false, nullptr, *GB, alpha, W->presentation().rounding() * monitor->m_scale, W->presentation().roundingPower(), M, monitor->m_scale,
                  g_pGlobalState->config.glassTheme->value() != "light", &INSET);
    // um deslocamento na caixa do vidro, em px dela, vira o mesmo deslocamento em px na amostra
    glUniform2f(prog->loc.texUVScale, sc<float>(GB->w / outBox.w * M.uvScale.x), sc<float>(GB->h / outBox.h * M.uvScale.y));

    glBindVertexArray(S.meshVao);
    g_pHyprOpenGL->bindArrayBuffer(S.meshVbo);
    glBufferData(GL_ARRAY_BUFFER, sc<GLsizeiptr>(data.size() * sizeof(float)), data.data(), GL_STREAM_DRAW);
    g_pHyprOpenGL->scissor(ctx, nullptr);
    glDrawArrays(GL_TRIANGLES, 0, sc<GLsizei>(verts.size()));
    glBindVertexArray(0);
    g_pHyprOpenGL->bindArrayBuffer(0);
}

void Glass::meshGlass(Render::CRenderContext& ctx, PHLWINDOW window, const SP<Render::IFramebuffer>& target, const CBox& outBox, const CBox& localBox,
                      const std::vector<SMeshVertex>& verts, float alpha) {
    if (!window || !wanted(window))
        return;
    if (const auto G = glassOf(window))
        G->renderMesh(ctx, window->m_monitor.lock(), target, outBox, localBox, verts, alpha);
}

// a posicao e o tamanho de verdade (o draw ve a geometria que quem chama substituir)
void CMineGlass::updateWindow(PHLWINDOW) {
    // um plugin pode repetir isto no meio do desenho, com outra geometria
    if (g_pHyprRenderer->context().active())
        return;
    const auto W = m_window.lock();
    if (!W)
        return;
    const auto POS  = W->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    const auto SIZE = W->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    if (POS == m_lastPos && SIZE == m_lastSize)
        return;
    m_lastPos  = POS;
    m_lastSize = SIZE;
    damageEntire();
    if (!Glass::wanted(W))
        return;
    const auto WS = W->m_workspace;
    if (WS && !WS->visible() && !WS->m_forceRendering && !WS->m_renderOffset->isBeingAnimated() && !WS->m_alpha->isBeingAnimated() &&
        !(W->m_state & Desktop::View::WINDOW_STATE_PINNED))
        return;
    bumpWindow(W);
}

// com a folga: o passe recortado deixaria na folga o quadro anterior, que viraria ruido na amostra
void CMineGlass::damageEntire() {
    const auto W = m_window.lock();
    if (!W)
        return;
    const auto WS  = W->m_workspace;
    const auto EXT = g_pDecorationPositioner->getWindowDecorationReserved(W);
    CBox       box = W->getWindowMainSurfaceBox();
    box            = CBox{box.x - EXT.topLeft.x, box.y - EXT.topLeft.y, box.w + EXT.topLeft.x + EXT.bottomRight.x, box.h + EXT.topLeft.y + EXT.bottomRight.y};
    if (WS && WS->m_renderOffset->isBeingAnimated() && !(W->m_state & Desktop::View::WINDOW_STATE_PINNED))
        box.translate(WS->m_renderOffset->value());
    box.translate(W->presentation().floatingOffset());
    const auto M = W->m_monitor.lock();
    box.expand(Glass::SAMPLE_PADDING_PX / (M ? M->m_scale : 1.F));
    g_pHyprRenderer->damageBox(box);
}

// ---- elemento do passe ----

std::vector<UP<IPassElement>> CMineGlassPassElement::draw(Render::CRenderContext& ctx) {
    if (m_data.frozen) {
        if (m_data.deco)
            m_data.deco->renderFrozen(ctx, ctx.m_data.pMonitor.lock());
        return {};
    }
    if (!m_data.deco || !m_data.deco->isCurrentPass(m_data.frameSerial, m_data.queueIndex))
        return {};
    m_data.deco->renderPass(ctx, ctx.m_data.pMonitor.lock(), m_data.a);
    return {};
}

std::optional<CBox> CMineGlassPassElement::paddedLogicalBox(Render::CRenderContext& ctx) const {
    if (!m_data.deco)
        return std::nullopt;
    const auto M = ctx.m_data.pMonitor.lock();
    // a caixa da amostra (janela opaca: so a faixa da barra): o redesenho do fundo que o live blur pede fica nela
    auto       box = m_data.deco->sampleBox(M);
    if (!box)
        return std::nullopt;
    // o boundingBox do passe e logico e relativo ao monitor
    const float SCALE = M->m_scale > 0 ? M->m_scale : 1.F;
    box->scale(1.0 / SCALE).expand(Glass::SAMPLE_PADDING_PX / SCALE).noNegativeSize().round();
    if (box->w <= 0 || box->h <= 0)
        return std::nullopt;
    return box;
}

std::optional<CBox> CMineGlassPassElement::boundingBox(Render::CRenderContext& ctx) {
    return paddedLogicalBox(ctx);
}

// so quando a amostra vai ser refeita: ai o Hyprland redesenha o fundo inteiro da caixa, mesmo sob janelas opacas acima. Tem de
// concordar com o boundingBox (live blur sem caixa derruba o compositor)
bool CMineGlassPassElement::needsLiveBlur(Render::CRenderContext& ctx) {
    // a congelada nunca amostra (e o pedido subiria para o passe de fora pelo elemento da janela deformada)
    if (m_data.frozen || !paddedLogicalBox(ctx))
        return false;
    const auto M   = ctx.m_data.pMonitor.lock();
    const auto BOX = m_data.deco->sampleBox(M);
    return BOX && m_data.deco->wantsResample(ctx, M, *BOX);
}
