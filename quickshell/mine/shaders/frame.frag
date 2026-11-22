#version 440
// Moldura desenhada na GPU: a tela menos o buraco (retangulo arredondado), unida as barras, paineis e avisos
// por uma mistura suave (smooth min cubico): as curvas onde eles encontram a moldura tem curvatura continua e,
// quando um bloco ainda e raso, ele sobe da moldura como uma gota. Borda com antialias analitico (sem multisample).
// Tecnica: campos de distancia com uniao suave (como a borda do Caelestia); implementacao propria.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 fill;      // cor da moldura (rgba, sem pre-multiplicar)
    vec2 res;       // tamanho em px
    vec4 hole;      // x0 y0 x1 y1 do buraco
    float holeR;    // raio dos cantos do buraco
    int count;      // blocos em uso (0..8)
    vec4 b0; vec4 b1; vec4 b2; vec4 b3; vec4 b4; vec4 b5; vec4 b6; vec4 b7;   // caixas: x0 y0 x1 y1
    vec4 p0; vec4 p1; vec4 p2; vec4 p3; vec4 p4; vec4 p5; vec4 p6; vec4 p7;   // x = raio dos cantos, y = raio da mistura
};

float sdBox(vec2 p, vec4 r, float rad) {
    vec2 c = (r.xy + r.zw) * 0.5;
    vec2 h = max((r.zw - r.xy) * 0.5, vec2(0.0));
    rad = clamp(rad, 0.0, min(h.x, h.y));
    vec2 q = abs(p - c) - h + rad;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
}

float smin(float a, float b, float k) {
    if (k <= 0.01) return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k * (1.0 / 6.0);
}

float add(float d, vec2 px, vec4 b, vec4 p) {
    // longe da caixa (mais que a mistura): nao muda nada, pula a conta
    vec2 c = (b.xy + b.zw) * 0.5, h = (b.zw - b.xy) * 0.5 + vec2(p.y + 2.0);
    if (abs(px.x - c.x) > h.x || abs(px.y - c.y) > h.y) return d;
    return smin(d, sdBox(px, b, p.x), p.y);
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    float d = -sdBox(px, hole, holeR);   // moldura = fora do buraco
    if (count > 0) d = add(d, px, b0, p0);
    if (count > 1) d = add(d, px, b1, p1);
    if (count > 2) d = add(d, px, b2, p2);
    if (count > 3) d = add(d, px, b3, p3);
    if (count > 4) d = add(d, px, b4, p4);
    if (count > 5) d = add(d, px, b5, p5);
    if (count > 6) d = add(d, px, b6, p6);
    if (count > 7) d = add(d, px, b7, p7);
    float w = max(fwidth(d), 0.0001);
    float a = clamp(0.5 - d / w, 0.0, 1.0) * fill.a * qt_Opacity;
    fragColor = vec4(fill.rgb * a, a);
}
