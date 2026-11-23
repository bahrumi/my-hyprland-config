#version 440
// Painel de vidro fosco (previa do estilo "fosco"): preenchimento claro e translucido em degrade, brilho de cima,
// borda de luz de 1 px em volta toda (forte no alto a esquerda, fraca embaixo a direita), um reflexo alongado no ponto
// da borda virado para a luz da janela (cada vidro tem o seu, conforme onde esta) e sombra macia embaixo.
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
    float spark;    // forca do reflexo (0..1)
    vec2 lamp;      // a luz, em px a partir do canto de cima a esquerda do cartao
    vec4 fillTop;   // rgba sem pre-multiplicar
    vec4 fillBot;
    vec4 rimHi;     // borda no alto a esquerda
    vec4 rimLo;     // borda embaixo a direita
};
float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
    vec2 p = qt_TexCoord0 * res - res * 0.5;
    vec2 h = max(res * 0.5 - pad, vec2(1.0));
    float d = sdBox(p, h, rad);
    float cov = clamp(0.5 - d, 0.0, 1.0);
    // reflexo: o ponto da borda na direcao da luz; mancha alongada ao longo da borda e estreita para dentro
    vec2 L = normalize(lamp - h + vec2(0.0, -0.001));
    float tx = h.x / max(abs(L.x), 1e-4), ty = h.y / max(abs(L.y), 1e-4);
    vec2 spot = L * min(tx, ty);
    vec2 nrm = ty < tx ? vec2(0.0, sign(L.y)) : vec2(sign(L.x), 0.0);
    vec2 dq = p - spot;
    float across = dot(dq, nrm);
    vec2 along = dq - nrm * across;
    float sA = clamp(length(h) * 0.45, 14.0, 90.0), sN = clamp(min(h.x, h.y) * 0.6, 8.0, 40.0);
    float hot = spark * exp(-dot(along, along) / (sA * sA) - across * across / (sN * sN));
    // sombra: mais estreita que o cartao e puxada para baixo (nas laterais quase nao aparece)
    float sh = 0.0;
    if (shadowA > 0.0 && pad > 0.5) {
        float ds = sdBox(p - vec2(0.0, pad * 0.45), h - vec2(pad * 0.2, 0.0), rad);
        sh = shadowA * (1.0 - smoothstep(-pad * 0.3, pad, ds)) * (1.0 - cov);
    }
    // halo por fora so quando ha margem (sem ela o quadrado do item cortava o halo nos cantos)
    float bloom = pad > 6.0 ? hot * 0.16 * (1.0 - smoothstep(0.0, 5.0, d)) * (1.0 - cov) : 0.0;
    vec4 outside = vec4(bloom) + vec4(0.0, 0.0, 0.0, sh) * (1.0 - bloom);
    if (d > 0.5) { fragColor = outside * qt_Opacity; return; }
    vec2 uv = (p + h) / (2.0 * h);
    vec4 f = mix(fillTop, fillBot, uv.y);
    f = vec4(f.rgb * f.a, f.a);
    float g = sheen * 0.09 * (1.0 - smoothstep(0.0, min(2.0 * h.y, 110.0), p.y + h.y));
    g += hot * 0.12 * (1.0 - smoothstep(0.0, 8.0, -d));
    f = vec4(g) + f * (1.0 - g);
    float band = cov - clamp(0.5 - (d + 1.0 + 0.5 * hot), 0.0, 1.0);
    vec4 r = mix(rimHi, rimLo, smoothstep(0.0, 0.9, clamp(uv.x * 0.35 + uv.y * 0.65, 0.0, 1.0)));
    r = mix(r, vec4(1.0, 1.0, 1.0, 0.8), hot);
    r = vec4(r.rgb * r.a, r.a) * band;
    vec4 o = r + f * cov * (1.0 - r.a);
    o += outside * (1.0 - o.a);
    fragColor = o * qt_Opacity;
}
