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
    vec4 clearBox;
    vec4 hole;      // x0 y0 x1 y1 do buraco
    float holeR;    // raio dos cantos do buraco
    int count;      // blocos em uso (0..8)
    float rimA;     // forca do brilho de vidro (0 = sem)
    vec4 rimCol;    // cor da luz da borda
    float frostK;   // vidro fosco: quanto o preenchimento puxa para o branco (0 = sem vidro)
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
    vec2 c = (b.xy + b.zw) * 0.5, h = (b.zw - b.xy) * 0.5 + vec2(p.y + 22.0);   // +22: a difusao da borda fica fora da caixa
    if (abs(px.x - c.x) > h.x || abs(px.y - c.y) > h.y) return d;
    return smin(d, sdBox(px, b, p.x), p.y);
}

// reflexo (vidro fosco): o ponto da borda de um bloco (barra, pilula, painel) virado para a luz; mancha alongada ao longo
// da borda e estreita para dentro. Se aquele lado estiver colado na moldura, a borda ali nao existe e o reflexo nao aparece
float spark(vec2 px, vec4 b, vec2 lamp) {
    vec2 c = (b.xy + b.zw) * 0.5, h = max((b.zw - b.xy) * 0.5, vec2(1.0));
    vec2 L = normalize(lamp - c + vec2(0.0, 0.001));
    float tx = h.x / max(abs(L.x), 1e-4), ty = h.y / max(abs(L.y), 1e-4);
    vec2 spot = c + L * min(tx, ty);
    vec2 nrm = ty < tx ? vec2(0.0, sign(L.y)) : vec2(sign(L.x), 0.0);
    vec2 dq = px - spot;
    float across = dot(dq, nrm);
    vec2 along = dq - nrm * across;
    float sA = clamp(length(h) * 0.45, 14.0, 90.0), sN = clamp(min(h.x, h.y) * 0.4, 6.0, 24.0);
    return exp(-dot(along, along) / (sA * sA) - across * across / (sN * sN));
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
    // numa SDF |grad d| ~ 1. Onde a conta pula uma caixa (o corte por AABB em add) a distancia salta e a derivada explode:
    // sem limite a cobertura virava 0.5 ali e desenhava um risco fino a alguns px dos paineis
    float gn = max(length(g), 0.0001), gl = clamp(gn, 0.5, 2.0);
    vec2 n = g / gn;                                       // aponta para fora da forma (para o buraco)
    float cov = clamp(0.5 - d / gl, 0.0, 1.0);
    if (d > 20.0 * gl) { fragColor = vec4(0.0); return; }
    // luz do vidro: vem de cima e um pouco da esquerda (as curvas viradas para ela brilham mais que a reta) e, ao longo da tela,
    // e mais forte num trecho e cai nas pontas, como o reflexo de uma janela no vidro (um fio uniforme parecia neon)
    // expoente baixo: a luz contorna as curvas e some aos poucos (com 3 ela apagava no meio da curva e a beirada escura aparecia)
    float lit = pow(max(dot(n, vec2(-0.33, -0.944)), 0.0), 1.6);
    // vidro fosco: no lugar do fio continuo nas bordas viradas para cima, um reflexo por bloco (e um na borda de cima do buraco),
    // no ponto virado para a luz. A luz fica dentro da tela, no alto (a luz da sala na frente do monitor): assim as barras
    // coladas na moldura tambem brilham na borda que aparece. So perto da borda (a conta e cara)
    float hot = 0.0;
    if (rimA > 0.001 && d > -14.0 * gl && d < 10.0 * gl) {
        vec2 lamp = vec2(res.x * 0.38, res.y * 0.28);
        // bordas do buraco (a beirada de dentro da moldura): um ponto em cada uma, alinhado com a luz, mais forte na mais perto
        vec2 hc = clamp(lamp, hole.xy + holeR, hole.zw - holeR);
        float fall = 0.55 * min(res.x, res.y), top = exp(-(lamp.y - hole.y) / fall);
        vec2 q = px - vec2(hc.x, hole.y);
        hot = exp(-q.x * q.x / 8100.0 - q.y * q.y / 64.0);
        q = px - vec2(hc.x, hole.w);
        hot = max(hot, exp(-(hole.w - lamp.y) / fall) / top * exp(-q.x * q.x / 8100.0 - q.y * q.y / 64.0));
        q = px - vec2(hole.x, hc.y);
        hot = max(hot, exp(-(lamp.x - hole.x) / fall) / top * exp(-q.y * q.y / 8100.0 - q.x * q.x / 64.0));
        q = px - vec2(hole.z, hc.y);
        hot = max(hot, exp(-(hole.z - lamp.x) / fall) / top * exp(-q.y * q.y / 8100.0 - q.x * q.x / 64.0));
        if (count > 0) hot = max(hot, spark(px, b0, lamp));
        if (count > 1) hot = max(hot, spark(px, b1, lamp));
        if (count > 2) hot = max(hot, spark(px, b2, lamp));
        if (count > 3) hot = max(hot, spark(px, b3, lamp));
        if (count > 4) hot = max(hot, spark(px, b4, lamp));
        if (count > 5) hot = max(hot, spark(px, b5, lamp));
        if (count > 6) hot = max(hot, spark(px, b6, lamp));
        if (count > 7) hot = max(hot, spark(px, b7, lamp));
        hot *= 0.65;
    }
    if (cov <= 0.0) {
        // por fora so um halo curto e discreto: o fundo daqui e desconhecido (wallpaper claro, app escuro) e luz so aparece no escuro;
        // grande, sumia no claro e exagerava no escuro. A difusao de verdade fica dentro do vidro (fundo conhecido, igual sempre).
        // Quase toda aditiva (alfa baixo): soma luz em vez de cobrir com cor (e fica abaixo do limite do desfoque do Hyprland)
        float o = d / gl;
        if (rimA <= 0.001 || hot <= 0.001) { fragColor = vec4(0.0); return; }
        float h = (0.18 * exp(-o * 1.0) + 0.05 * exp(-o * 0.35)) * hot * rimA * qt_Opacity;
        fragColor = vec4(rimCol.rgb * h, h * 0.3);
        return;
    }
    vec3 col = mix(fill.rgb, vec3(1.0), frostK);
    float a = fill.a;
    if (rimA > 0.001) {
        float ins = -d / gl;                               // px para dentro da borda
        // ~1 px colado na beirada: cobre tambem os pixels de antialias (senao a beirada escura aparecia por fora do fio)
        float stroke = 1.0 - smoothstep(0.7, 1.5, ins);
        // difusao para dentro: a luz entra pela borda e se espalha no vidro, curta (some em ~10 px): mais funda, tingia por baixo
        // do conteudo (a busca do seletor, a ~20 px do topo, ficava num degrade estranho)
        float glow = exp(-ins * 0.22);
        float shade = max(dot(n, vec2(0.243, 0.970)), 0.0);    // virada para baixo
        // vidro fosco: um fio bem fraco na borda toda e o reflexo onde a borda olha para a luz
        float edge = 0.12 + 0.12 * lit + 0.65 * hot;
        col = mix(col, rimCol.rgb, clamp(glow * hot * rimA * 0.25, 0.0, 0.25));
        col = mix(col, rimCol.rgb, clamp(stroke * edge * rimA * 1.6, 0.0, 0.9));
        col *= 1.0 - (1.0 - smoothstep(0.0, 10.0, ins)) * shade * 0.08 * rimA;
        a = mix(a, 1.0, clamp(stroke * rimA * 0.45 * edge, 0.0, 1.0));
    }
    a *= cov * qt_Opacity;
    fragColor = vec4(col * a, a);
}
