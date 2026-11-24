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
    vec4 glint;     // cintilos: x comprimento, y espacamento, z forca, w deslocamento (px)
    float glintT;   // espessura dos cintilos (1 = a do fio de luz)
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

// cintilos (vidro fosco): varios pontos pequenos e sutis ao longo da borda, em lugares sem padrao (hash por trecho de 220 px;
// ~1/4 dos trechos fica sem), mais fortes onde a borda olha para a luz. Coordenada ao longo da borda: x nas bordas
// deitadas, y nas de pe (deslocado para nao repetir o desenho das deitadas)
float glint1(float t) {
    t += glint.w;
    float sp = 220.0 * glint.y, c = floor(t / sp), g = 0.0;
    for (int i = -1; i <= 1; i++) {
        float k = c + float(i);
        float h1 = fract(sin(k * 127.1) * 43758.5453), h2 = fract(sin(k * 311.7) * 24634.6345);
        float x = (k + 0.2 + 0.6 * h1) * sp, w = (32.0 + 34.0 * h2) * glint.x;
        g = max(g, (h2 < 0.25 ? 0.0 : 0.55 + 0.45 * h2) * exp(-(t - x) * (t - x) / (w * w)));   // ~1/4 dos trechos vazios; os outros com forca minima
    }
    return g;
}
float glints(vec2 px, vec2 n, float lit) {
    // nas curvas dos cantos as duas coordenadas se misturam aos poucos (trocar de uma vez cortava seco o cintilo ali)
    float wy = smoothstep(0.3, 0.7, abs(n.y));
    float g = (wy < 0.999 ? glint1(px.y + 5000.0) * (1.0 - wy) : 0.0) + (wy > 0.001 ? glint1(px.x) * wy : 0.0);   // so a conta que precisa
    return g * (0.85 + 0.15 * lit);   // a moldura inteira cintila (a borda de cima, virada para baixo, tambem); a luz so reforca um pouco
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
    // vidro fosco: no lugar do fio continuo nas bordas viradas para cima, cintilos pequenos espalhados pela borda.
    // So perto da borda
    float hot = 0.0;
    if (rimA > 0.001 && d > -14.0 * gl && d < 10.0 * gl) hot = glint.z * glints(px, n, lit);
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
        // o cintilo tem um fio proprio, da espessura escolhida (glintT 1 = o mesmo fio de luz)
        float gs = 1.0 - smoothstep(0.7 * glintT, 1.5 * glintT, ins);
        float edge = 0.12 + 0.12 * lit;
        col = mix(col, rimCol.rgb, clamp(glow * hot * rimA * 0.3, 0.0, 0.3));
        col = mix(col, rimCol.rgb, clamp(stroke * edge * rimA * 1.6 + gs * hot * (1.36 * rimA + 0.4), 0.0, 0.95));
        col *= 1.0 - (1.0 - smoothstep(0.0, 10.0, ins)) * shade * 0.08 * rimA;
        // no cintilo o pixel fica quase opaco: translucido, sobre um wallpaper claro ele ficava mais escuro que o fundo e sumia
        a = mix(a, 1.0, clamp(stroke * rimA * 0.45 * edge + gs * hot * (0.3825 * rimA + 0.6), 0.0, 1.0));
    }
    a *= cov * qt_Opacity;
    fragColor = vec4(col * a, a);
}
