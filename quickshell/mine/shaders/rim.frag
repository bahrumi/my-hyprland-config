#version 440
// Borda de vidro para superficies flutuantes arredondadas (janela de configuracoes, launcher, popups, avisos):
// a mesma luz da moldura (faixa fina por dentro da borda, mais forte em cima) desenhada por cima do fundo.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;       // tamanho em px
    float rad;      // raio dos cantos
    float rimA;     // forca
    vec4 rimCol;    // cor da luz
};
float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
    vec2 p = qt_TexCoord0 * res - res * 0.5;
    float d = sdBox(p, res * 0.5, rad);
    if (d > 0.5) { fragColor = vec4(0.0); return; }
    vec2 g = vec2(dFdx(d) / dFdx(p.x), dFdy(d) / dFdy(p.y));   // espaco do item (o y do framebuffer do OpenGL e invertido)
    float gl = max(length(g), 0.0001);
    vec2 n = g / gl;
    float ins = -d / gl;
    float stroke = smoothstep(-0.2, 0.8, ins) * (1.0 - smoothstep(1.2, 2.2, ins));
    float glow = 1.0 - smoothstep(0.0, 12.0, ins);
    float up = max(-n.y, 0.0), lit = up * up * up;   // so o topo (as laterais ficavam com um fio claro)
    float cov = clamp(0.5 - d / gl, 0.0, 1.0);   // antialias do limite de fora (sem isto o fio cortava seco: serrilhado)
    float a = clamp((stroke * (0.10 + 0.90 * lit) + glow * lit * 0.08) * rimA, 0.0, 1.0) * cov * rimCol.a * qt_Opacity;
    fragColor = vec4(rimCol.rgb * a, a);
}
