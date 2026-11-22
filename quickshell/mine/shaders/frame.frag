#version 440
// Moldura desenhada na GPU: a tela menos o buraco (retangulo arredondado), unida as barras, paineis e avisos
// por uma mistura suave (smooth min cubico): as curvas onde eles encontram a moldura tem curvatura continua e,
// quando um bloco ainda e raso, ele sobe da moldura como uma gota. Borda com antialias analitico (sem multisample).
// Vidro: faixa fina de luz logo dentro da borda, mais forte onde a borda olha para cima (luz vinda de cima), halo interno
// fraco e a borda virada para baixo um pouco mais escura (espessura). Ideia das faixas e da normal pelo gradiente da distancia:
// liquidglass (ybouane), tutorial Codrops de liquid glass, Liquid Glass da Apple (WWDC25: a luz se concentra nas bordas).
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
    float rimA;     // forca do brilho de vidro (0 = sem)
    vec4 rimCol;    // cor da luz da borda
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
    // gradiente no espaco do item (y para baixo): dividir pela derivada da posicao corrige o eixo y do framebuffer
    // (no OpenGL ele cresce para cima e a luz acendia as bordas erradas)
    vec2 g = vec2(dFdx(d) / dFdx(px.x), dFdy(d) / dFdy(px.y));
    float gl = max(length(g), 0.0001);
    float cov = clamp(0.5 - d / gl, 0.0, 1.0);
    if (cov <= 0.0) { fragColor = vec4(0.0); return; }
    vec3 col = fill.rgb;
    float a = fill.a;
    if (rimA > 0.001) {
        vec2 n = g / gl;                                   // aponta para fora da forma (para o buraco)
        float ins = -d / gl;                               // px para dentro da borda
        float stroke = smoothstep(-0.2, 0.8, ins) * (1.0 - smoothstep(1.3, 2.3, ins));
        float glow = 1.0 - smoothstep(0.0, 10.0, ins);
        // so borda virada de verdade para cima (topo das barras e cartoes); as laterais ficavam com um fio claro (parecia defeito)
        float up = max(-n.y, 0.0), lit = up * up * up;
        float shade = max(dot(n, vec2(0.243, 0.970)), 0.0);    // virada para baixo
        // so a borda que olha para cima pega luz (um contorno claro uniforme virava linha dupla com a borda das janelas)
        float hl = stroke * lit + glow * lit * 0.18;
        col = mix(col, rimCol.rgb, clamp(hl * rimA, 0.0, 1.0));
        col *= 1.0 - glow * shade * 0.22 * rimA;
        a = mix(a, 1.0, clamp(stroke * rimA * 0.5 * lit, 0.0, 1.0));
    }
    a *= cov * qt_Opacity;
    fragColor = vec4(col * a, a);
}
