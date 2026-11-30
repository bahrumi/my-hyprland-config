#version 440
// Painel de vidro fosco: preenchimento claro e translucido em degrade, brilho de cima,
// borda de luz de 1 px em volta toda (forte no alto a esquerda, fraca embaixo a direita), cintilos pequenos espalhados
// pela borda (mais fortes onde ela olha para a luz da janela) e sombra macia embaixo.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;       // tamanho do efeito em px (cartao + pad dos dois lados)
    float pad;      // margem por fora para a sombra
    float rad;      // raio dos cantos
    float sheen;    // brilho de cima (0..1)
    float shadowA;  // forca da sombra
    float spark;    // forca dos cintilos (0..1)
    vec4 glint;     // cintilos: x comprimento, y espacamento, z forca, w deslocamento (px)
    float glintT;   // espessura dos cintilos (1 = a do fio de luz)
    vec2 lamp;      // a luz, em px a partir do canto de cima a esquerda do cartao
    vec4 fillTop;   // rgba ja pre-multiplicado (o Qt passa as cores do ShaderEffect assim)
    vec4 fillBot;
    vec4 rimHi;     // borda no alto a esquerda
    vec4 rimLo;     // borda embaixo a direita
};
float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
// cintilos: varios pontos pequenos e sutis ao longo da borda, em lugares sem padrao (hash por trecho de 120 px; ~metade fica
// sem), mais fortes onde a borda olha para a luz (o mesmo da moldura). Semente pelo tamanho: vidros de tamanhos diferentes
// tem desenhos diferentes e o desenho nao pula quando o vidro so muda de lugar
float glints(vec2 p, vec2 h, vec2 lampC) {
    bool horiz = (h.x - abs(p.x)) > (h.y - abs(p.y));
    vec2 en = horiz ? vec2(0.0, sign(p.y)) : vec2(sign(p.x), 0.0);
    float lit = max(dot(en, normalize(lampC - p + vec2(0.0, 0.001))), 0.0);
    float t = (horiz ? p.x + (p.y < 0.0 ? 0.0 : 3000.0) : p.y + (p.x < 0.0 ? 5000.0 : 8000.0)) + floor(h.x * 0.7 + h.y * 1.3) * 13.0 + glint.w;
    float sp = 120.0 * glint.y, c = floor(t / sp), g = 0.0;
    for (int i = -1; i <= 1; i++) {
        float k = c + float(i);
        float h1 = fract(sin(k * 127.1) * 43758.5453), h2 = fract(sin(k * 311.7) * 24634.6345);
        float x = (k + 0.2 + 0.6 * h1) * sp, w = (13.0 + 14.0 * h2) * glint.x;
        g = max(g, smoothstep(0.35, 1.0, h2) * exp(-(t - x) * (t - x) / (w * w)));
    }
    return g * (0.3 + 0.7 * lit);
}
void main() {
    vec2 p = qt_TexCoord0 * res - res * 0.5;
    vec2 h = max(res * 0.5 - pad, vec2(1.0));
    float d = sdBox(p, h, rad);
    float cov = clamp(0.5 - d, 0.0, 1.0);
    // cintilos espalhados pela borda (so perto dela: no miolo nao servem)
    float hot = d > -8.0 ? glint.z * spark * 0.8 * glints(p, h, lamp - h) : 0.0;
    // sombra: mais estreita que o cartao e puxada para baixo (nas laterais quase nao aparece)
    float sh = 0.0;
    if (shadowA > 0.0 && pad > 0.5) {
        float ds = sdBox(p - vec2(0.0, pad * 0.45), h - vec2(pad * 0.2, 0.0), rad);
        sh = shadowA * (1.0 - smoothstep(-pad * 0.3, pad, ds)) * (1.0 - cov);
    }
    // halo por fora so quando ha margem (sem ela o quadrado do item cortava o halo nos cantos)
    float bloom = pad > 6.0 ? hot * 0.08 * (1.0 - smoothstep(0.0, 4.0, d)) * (1.0 - cov) : 0.0;
    vec4 outside = vec4(bloom) + vec4(0.0, 0.0, 0.0, sh) * (1.0 - bloom);
    if (d > 0.5) { fragColor = outside * qt_Opacity; return; }
    vec2 uv = (p + h) / (2.0 * h);
    vec4 f = mix(fillTop, fillBot, uv.y);
    // sem multiplicar de novo: a cor ja chega pre-multiplicada (multiplicar outra vez fazia o branco virar cinza, um veu
    // escuro no modo claro; o Frost entrega a cor do escuro ja escurecida, para o visual dele nao mudar)
    float g = sheen * 0.09 * (1.0 - smoothstep(0.0, min(2.0 * h.y, 110.0), p.y + h.y));
    g += hot * 0.06 * (1.0 - smoothstep(0.0, 6.0, -d));
    f = vec4(g) + f * (1.0 - g);
    float band = cov - clamp(0.5 - (d + 1.0 + (glintT - 0.8) * hot), 0.0, 1.0);   // no cintilo o fio engrossa para dentro
    vec4 r = mix(rimHi, rimLo, smoothstep(0.0, 0.9, clamp(uv.x * 0.35 + uv.y * 0.65, 0.0, 1.0)));
    r = mix(r, vec4(0.6), hot);
    r *= band;
    vec4 o = r + f * cov * (1.0 - r.a);
    o += outside * (1.0 - o.a);
    fragColor = o * qt_Opacity;
}
