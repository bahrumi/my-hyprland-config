#include "genie.hpp"
#include "globals.hpp"
#include "glass.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/ClearPassElement.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/output/Monitor.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <format>
#include <optional>
#include <vector>
#include <any>
#include <sstream>
#include <utility>

// a lista de transformadores so expoe tirar todos os inativos (o que tambem levaria o da gelatina); o genie tira so o dele. Por ultimo,
// depois de tudo que ela inclui, para o truque so valer para ela
#define private public
#include <hyprland/src/render/transformer/TransformerList.hpp>
#undef private

using namespace Render;

namespace {
    // malha: poucas colunas (cada linha atravessa reta) e muitas linhas ao longo do caminho, onde a curva do funil acontece
    constexpr int COLS = 10, ROWS = 48;

    double smooth(double e0, double e1, double x) {
        const double t = std::clamp((x - e0) / (e1 - e0), 0.0, 1.0);
        return t * t * (3.0 - 2.0 * t);
    }

    class CGenieTransformer : public IWindowTransformer {
      public:
        explicit CGenieTransformer(PHLWINDOWREF window) : m_window(window) {}

        bool           m_on = true;
        double         m_p  = 0; // 0 = a janela inteira, 1 = dentro do icone
        Genie::STarget m_target;

        SWindowTransformBuffer transform(CRenderContext& ctx, const SWindowTransformBuffer& in, const SWindowTransformContext& context) override;
        int                    priority() const override {
            return 20; // depois da gelatina
        }
        bool active() const override {
            return m_on;
        }
        CBox transformedExtents(const CBox& currentBox) const override;
        CBox sourceBoxForOutput(const CBox&, const CBox& inputBox) const override {
            return inputBox; // a janela inteira vai para o funil
        }

      private:
        CBox         targetBox() const; // o icone, em coordenadas logicas locais do monitor (as da caixa da janela)
        PHLWINDOWREF m_window;
    };

    CBox CGenieTransformer::targetBox() const {
        const auto     W      = m_window.lock();
        const auto     M      = W ? W->m_monitor.lock() : nullptr;
        const Vector2D ORIGIN = M ? M->m_position : Vector2D{};
        const double   S      = std::max(8.0, m_target.size);
        return {m_target.x - ORIGIN.x - S / 2, m_target.y - ORIGIN.y - S / 2, S, S};
    }

    CBox CGenieTransformer::transformedExtents(const CBox& currentBox) const {
        if (!m_on)
            return currentBox;
        const auto   T  = targetBox();
        const double X1 = std::min(currentBox.x, T.x), Y1 = std::min(currentBox.y, T.y);
        const double X2 = std::max(currentBox.x + currentBox.w, T.x + T.w), Y2 = std::max(currentBox.y + currentBox.h, T.y + T.h);
        return CBox{X1, Y1, X2 - X1, Y2 - Y1}.expand(2);
    }

    // mesmo caminho da gelatina (quadro de trabalho, limpo, malha desenhada nele), com a malha do funil
    SWindowTransformBuffer CGenieTransformer::transform(CRenderContext& ctx, const SWindowTransformBuffer& in, const SWindowTransformContext& context) {
        const auto MON = context.monitor.lock();
        if (!m_on || context.standalone || context.renderingSnapshot || !MON || !in.framebuffer || !in.framebuffer->getTexture())
            return in;

        const double SCALE  = MON->m_scale;
        const auto   CANVAS = pixelBoxForLogical(context.outputBox.copy().expand(1.0 / SCALE), SCALE);
        if (CANVAS.empty())
            return in;
        const auto OUT = g_pHyprRenderer->getWorkBuffer(ctx, CANVAS.size());
        if (!OUT)
            return {.framebuffer = in.framebuffer, .box = in.box, .success = false};

        const CBox     SRC     = context.currentBox.copy().scale(SCALE);
        const CBox     OUTBOX  = transformedExtents(context.currentBox).scale(SCALE);
        const CBox     LOCAL   = OUTBOX.copy().translate(-CANVAS.pos());
        const CBox     TGT     = targetBox().scale(SCALE);
        const auto     TEX     = in.framebuffer->getTexture();
        const Vector2D TEXSIZE = TEX->m_size;
        if (SRC.empty() || OUTBOX.empty() || TEXSIZE.x <= 0 || TEXSIZE.y <= 0)
            return in;

        // o caminho segue o lado em que o icone esta mais longe da janela (dock embaixo, em cima ou nas laterais)
        const double TCX  = TGT.x + TGT.w / 2, TCY = TGT.y + TGT.h / 2;
        const double OUTX = TCX < SRC.x ? SRC.x - TCX : std::max(0.0, TCX - (SRC.x + SRC.w));
        const double OUTY = TCY < SRC.y ? SRC.y - TCY : std::max(0.0, TCY - (SRC.y + SRC.h));
        const bool   VERT = OUTY >= OUTX;
        const bool   NEG  = VERT ? TCY < SRC.y + SRC.h / 2 : TCX < SRC.x + SRC.w / 2; // icone acima ou a esquerda
        // referencial do caminho: "a" ao longo (cresce rumo ao icone), "c" atravessado
        const double A0 = NEG ? -(VERT ? SRC.y + SRC.h : SRC.x + SRC.w) : (VERT ? SRC.y : SRC.x); // lado mais longe do icone
        const double L  = VERT ? SRC.h : SRC.w;
        const double C0 = VERT ? SRC.x : SRC.y, W = VERT ? SRC.w : SRC.h;
        const double TA = std::max(NEG ? -(VERT ? TCY : TCX) : (VERT ? TCY : TCX), A0 + L); // nunca antes do fim da janela
        const double TC = VERT ? TCX : TCY, TW = VERT ? TGT.w : TGT.h;

        const double P      = std::clamp(m_p, 0.0, 1.0);
        const double FUNNEL = smooth(0.0, 0.45, P); // o funil se forma no comeco, estreitando o lado do icone

        const auto   vertex = [&](int i, int j) -> SMeshRenderVertex {
            const double U = sc<double>(i) / (COLS - 1), V = sc<double>(j) / (ROWS - 1); // V: 0 no lado longe, 1 no lado do icone
            const double AR = A0 + V * L, CR = C0 + U * W;
            // as linhas do lado do icone descem primeiro; todas chegam nele no fim
            const double DELAY = (1.0 - V) * 0.4;
            const double A     = AR + (TA - AR) * smooth(DELAY, DELAY + 0.6, P);
            const double F     = smooth(0.0, 1.0, (A - A0) / std::max(1.0, TA - A0)) * FUNNEL;
            const double LEFT  = C0 + (TC - TW / 2 - C0) * F;
            const double RIGHT = C0 + W + (TC + TW / 2 - (C0 + W)) * F;
            const double C     = LEFT + (RIGHT - LEFT) * U;
            const double X = VERT ? C : (NEG ? -A : A), Y = VERT ? (NEG ? -A : A) : C;
            const double RX = VERT ? CR : (NEG ? -AR : AR), RY = VERT ? (NEG ? -AR : AR) : CR;
            return {
                  .x = sc<float>((X - OUTBOX.x) / OUTBOX.w),
                  .y = sc<float>((Y - OUTBOX.y) / OUTBOX.h),
                  .u = sc<float>((RX - in.box.x) / TEXSIZE.x),
                  .v = sc<float>((RY - in.box.y) / TEXSIZE.y),
            };
        };
        std::vector<SMeshRenderVertex> verts;
        verts.reserve((COLS - 1) * (ROWS - 1) * 6);
        for (int j = 0; j < ROWS - 1; ++j) {
            for (int i = 0; i < COLS - 1; ++i) {
                verts.emplace_back(vertex(i, j));
                verts.emplace_back(vertex(i, j + 1));
                verts.emplace_back(vertex(i + 1, j));
                verts.emplace_back(vertex(i + 1, j));
                verts.emplace_back(vertex(i, j + 1));
                verts.emplace_back(vertex(i + 1, j + 1));
            }
        }

        GL::CFramebufferBindingGuard bindings{g_pHyprRenderer->glBackend()};
        auto                         state = ctx.saveDrawState();
        auto&                        rd    = ctx.m_data;
        g_pHyprRenderer->bindFB(ctx, OUT);
        rd.damage = CRegion{0, 0, sc<int>(CANVAS.w), sc<int>(CANVAS.h)};
        rd.fbSize = CANVAS.size();
        g_pHyprRenderer->setProjectionType(ctx, RPT_EXPORT);
        g_pHyprRenderer->draw(ctx, CClearPassElement::SClearData{CHyprColor(0, 0, 0, 0)});
        const float ALPHA = sc<float>(1.0 - 0.6 * smooth(0.8, 1.0, P)); // o fio final some no icone
        // o vidro por baixo, na mesma malha, lendo o fundo de verdade (o wallpaper fica parado; so a forma anda)
        if (const auto W = m_window.lock(); W && Glass::wanted(W)) {
            std::vector<Glass::SMeshVertex> glassVerts;
            glassVerts.reserve(verts.size());
            for (const auto& v : verts)
                glassVerts.push_back({v.x, v.y, sc<float>(v.u * TEXSIZE.x + in.box.x), sc<float>(v.v * TEXSIZE.y + in.box.y)});
            Glass::meshGlass(ctx, W, OUT, OUTBOX, LOCAL, glassVerts, ALPHA);
        }
        GL::g_pHyprOpenGL->renderTextureMesh(ctx, TEX, LOCAL, verts,
                                             GL::CHyprOpenGLImpl::STextureRenderData{
                                                 .damage   = &rd.damage,
                                                 .a        = ALPHA,
                                                 .allowDim = false, // a janela ja veio escurecida
                                             });
        return {.framebuffer = OUT, .box = CANVAS};
    }

    struct SAnim {
        PHLWINDOWREF                          window;
        std::chrono::steady_clock::time_point start;
        double                                from = 0, to = 1, ms = 500;
    };

    std::vector<SAnim>                                                               g_anims;
    std::unordered_map<std::string, std::unordered_map<std::string, Genie::STarget>> g_targets;
    std::vector<PHLWINDOWREF>                                                        g_minimized; // foram para special:min: a volta anima
    CHyprSignalListener                                                              g_tickListener, g_moveListener;

    CGenieTransformer*                                                               transformerOf(PHLWINDOW w) {
        return w->effects().transformers()->get<CGenieTransformer>();
    }

    void drop(PHLWINDOW w) {
        std::erase_if(w->effects().transformers()->m_transformers, [](const auto& t) { return dc<CGenieTransformer*>(t.get()) != nullptr; });
    }

    bool on() {
        return g_pGlobalState->config.genie->value() && g_pGlobalState->config.enabled->value();
    }

    void moveToMin(PHLWINDOW w) {
        (void)Config::Actions::moveToWorkspace("special:min", true, w);
    }

    // o icone da janela na dock da mesma tela; senao o centro dessa dock; senao o icone em outra tela; senao a borda de baixo
    std::optional<Genie::STarget> targetFor(PHLWINDOW w) {
        const auto ADDR = std::format("0x{:x}", (uintptr_t)w.get());
        const auto M    = w->m_monitor.lock();
        const auto ONM  = [&](const Genie::STarget& t) {
            return M && t.x >= M->m_position.x && t.y >= M->m_position.y && t.x < M->m_position.x + M->m_size.x && t.y < M->m_position.y + M->m_size.y;
        };
        std::optional<Genie::STarget> other, dock;
        for (auto& [inst, map] : g_targets) {
            if (const auto IT = map.find(ADDR); IT != map.end()) {
                if (ONM(IT->second))
                    return IT->second;
                other = IT->second;
            }
            if (const auto IT = map.find("default"); IT != map.end() && ONM(IT->second))
                dock = IT->second;
        }
        if (dock)
            return dock;
        if (other)
            return other;
        if (M)
            return Genie::STarget{M->m_position.x + M->m_size.x / 2, M->m_position.y + M->m_size.y, 48};
        return std::nullopt;
    }

    void start(PHLWINDOW w, double from, double to, const Genie::STarget& target) {
        auto* t = transformerOf(w);
        if (!t)
            t = w->effects().transformers()->emplace<CGenieTransformer>(PHLWINDOWREF{w});
        t->m_on     = true;
        t->m_target = target;
        t->m_p      = from;
        std::erase_if(g_anims, [&](const SAnim& a) { return a.window.lock() == w; });
        const double MS = std::max<int64_t>(100, g_pGlobalState->config.genieDuration->value()) * std::abs(to - from);
        g_anims.push_back({PHLWINDOWREF{w}, std::chrono::steady_clock::now(), from, to, MS});
        g_pHyprRenderer->damageWindow(w);
        if (Animation::mgr())
            Animation::mgr()->requestTick();
    }

    void tick() {
        if (g_anims.empty())
            return;
        const auto             NOW = std::chrono::steady_clock::now();
        std::vector<PHLWINDOW> toMin;
        for (auto it = g_anims.begin(); it != g_anims.end();) {
            const auto W = it->window.lock();
            auto*      T = W ? transformerOf(W) : nullptr;
            if (!W || !T) {
                it = g_anims.erase(it);
                continue;
            }
            const double E = it->ms <= 0 ? 1.0 : std::clamp(std::chrono::duration<double, std::milli>(NOW - it->start).count() / it->ms, 0.0, 1.0);
            T->m_p         = it->from + (it->to - it->from) * E;
            g_pHyprRenderer->damageWindow(W); // a caixa do transformador: janela e icone
            if (const auto M = W->m_monitor.lock())
                M->scheduleFrame(Aquamarine::IOutput::AQ_SCHEDULE_ANIMATION);
            if (E >= 1.0) {
                // minimizada: o transformador fica parado no icone enquanto ela esta escondida (sem quadro da janela inteira no fim),
                // e a volta sai dali. Restaurada: sai
                if (it->to >= 1.0)
                    toMin.push_back(W);
                else
                    drop(W);
                it = g_anims.erase(it);
                continue;
            }
            ++it;
        }
        for (const auto& w : toMin)
            moveToMin(w);
        if (!g_anims.empty() && Animation::mgr())
            Animation::mgr()->requestTick();
    }

    void onMove(PHLWINDOW w, PHLWORKSPACE ws) {
        if (!w || !ws)
            return;
        if (ws->addressableName() == "special:min") {
            if (std::ranges::none_of(g_minimized, [&](const auto& m) { return m.lock() == w; }))
                g_minimized.emplace_back(w);
            return;
        }
        const bool WAS = std::erase_if(g_minimized, [&](const auto& m) { return m.expired() || m.lock() == w; }) > 0;
        auto*      T   = transformerOf(w);
        if (!WAS && !(T && T->m_on))
            return;
        const auto TARGET = targetFor(w);
        if (!on() || !TARGET || !validMapped(w)) {
            std::erase_if(g_anims, [&](const SAnim& a) { return a.window.lock() == w; });
            if (T) {
                drop(w);
                g_pHyprRenderer->damageWindow(w);
            }
            return;
        }
        // de volta do special:min (ou desistiu no meio do minimizar): faz o caminho de volta de onde estiver
        start(w, T && T->m_on ? T->m_p : 1.0, 0.0, T && T->m_on ? T->m_target : *TARGET);
    }
}

void Genie::setTargets(const std::string& instance, std::unordered_map<std::string, STarget>&& targets) {
    g_targets[instance] = std::move(targets);
}

void Genie::minimize(PHLWINDOW w) {
    if (!validMapped(w) || !w->m_workspace || w->m_workspace->addressableName() == "special:min")
        return;
    if (std::ranges::any_of(g_anims, [&](const SAnim& a) { return a.window.lock() == w && a.to >= 1.0; }))
        return; // ja indo
    const auto TARGET = targetFor(w);
    if (!on() || !TARGET || Fullscreen::controller()->isFullscreen(w)) {
        moveToMin(w);
        return;
    }
    const auto* T = transformerOf(w);
    start(w, T && T->m_on ? T->m_p : 0.0, 1.0, *TARGET);
}

bool Genie::active(PHLWINDOW w) {
    const auto* T = w ? transformerOf(w) : nullptr;
    return T && T->m_on;
}

void Genie::init() {
    g_tickListener = Event::bus()->m_events.tick.listen([] { tick(); });
    g_moveListener = Event::bus()->m_events.window.moveToWorkspace.listen([](PHLWINDOW w, PHLWORKSPACE ws) { onMove(w, ws); });
}

// ao descarregar: o codigo do transformador sai junto com o plugin, entao nenhum pode ficar nas janelas
void Genie::clear() {
    g_tickListener.reset();
    g_moveListener.reset();
    g_anims.clear();
    g_minimized.clear();
    for (const auto& w : Desktop::windowState()->windows())
        if (w && transformerOf(w))
            drop(w);
}
