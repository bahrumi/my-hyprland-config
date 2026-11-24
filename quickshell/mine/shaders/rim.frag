#version 440
// Borda de vidro fosco para superficies flutuantes arredondadas (janela de configuracoes, launcher, popups, avisos):
// fio de luz de 1 px em volta toda (forte no alto a esquerda, fraco embaixo a direita), brilho leve de cima e cintilos
// pequenos espalhados pela borda, mais fortes onde ela olha para a luz da janela. Desenhada por cima do fundo (o Rectangle da superficie).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;       // tamanho em px
    float rad;      // raio dos cantos
    float rimA;     // forca (Settings.glassRim / 100; 0,4 = o padrao do usuario)
    vec4 rimCol;    // cor da luz
    vec4 glint;     // cintilos: x comprimento, y espacamento, z forca, w deslocamento (px)
    float glintT;   // espessura dos cintilos (1 = a do fio de luz)
    vec2 lamp;      // a luz, em px a partir do canto de cima a esquerda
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
    vec2 h = res * 0.5;
    vec2 p = qt_TexCoord0 * res - h;
    float d = sdBox(p, h, rad);
    if (d > 0.5) { fragColor = vec4(0.0); return; }
    float cov = clamp(0.5 - d, 0.0, 1.0);
    // cintilos espalhados pela borda (so perto dela: no miolo nao servem)
    float hot = d > -8.0 ? glint.z * 0.7 * glints(p, h, lamp - h) : 0.0;
    float k = min(rimA * 2.5, 2.2);
    float band = cov - clamp(0.5 - (d + 1.0 + (glintT - 0.8) * hot), 0.0, 1.0);   // no cintilo o fio engrossa para dentro
    float ramp = mix(0.40, 0.09, smoothstep(0.0, 0.9, clamp(qt_TexCoord0.x * 0.35 + qt_TexCoord0.y * 0.65, 0.0, 1.0)));
    float a = band * clamp(mix(ramp, 0.6, hot) * k, 0.0, 1.0);
    float glow = 0.05 * (1.0 - smoothstep(0.0, min(res.y, 110.0), p.y + h.y)) + hot * 0.06 * (1.0 - smoothstep(0.0, 6.0, -d));
    a = clamp(a + glow * k * cov * (1.0 - a), 0.0, 1.0) * rimCol.a * qt_Opacity;
    fragColor = vec4(rimCol.rgb * a, a);
}
