#version 440
// Borda de vidro fosco para superficies flutuantes arredondadas (janela de configuracoes, launcher, popups, avisos):
// fio de luz de 1 px em volta toda (forte no alto a esquerda, fraco embaixo a direita), brilho leve de cima e um reflexo
// alongado no ponto da borda virado para a luz da janela. Desenhada por cima do fundo (o Rectangle da superficie).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;       // tamanho em px
    float rad;      // raio dos cantos
    float rimA;     // forca (Settings.glassRim / 100; 0,4 = o padrao do usuario)
    vec4 rimCol;    // cor da luz
    vec2 lamp;      // a luz, em px a partir do canto de cima a esquerda
};
float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
    vec2 h = res * 0.5;
    vec2 p = qt_TexCoord0 * res - h;
    float d = sdBox(p, h, rad);
    if (d > 0.5) { fragColor = vec4(0.0); return; }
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
    float hot = 0.85 * exp(-dot(along, along) / (sA * sA) - across * across / (sN * sN));
    float k = min(rimA * 2.5, 2.2);
    float band = cov - clamp(0.5 - (d + 1.0 + 0.5 * hot), 0.0, 1.0);
    float ramp = mix(0.40, 0.09, smoothstep(0.0, 0.9, clamp(qt_TexCoord0.x * 0.35 + qt_TexCoord0.y * 0.65, 0.0, 1.0)));
    float a = band * clamp(mix(ramp, 0.8, hot) * k, 0.0, 1.0);
    float glow = 0.05 * (1.0 - smoothstep(0.0, min(res.y, 110.0), p.y + h.y)) + hot * 0.12 * (1.0 - smoothstep(0.0, 8.0, -d));
    a = clamp(a + glow * k * cov * (1.0 - a), 0.0, 1.0) * rimCol.a * qt_Opacity;
    fragColor = vec4(rimCol.rgb * a, a);
}
