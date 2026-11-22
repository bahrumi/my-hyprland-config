#version 440
// barrinhas do visualizador da barra (ate 32), pontas redondas, com antialias: o SpectrumBars.qml so troca uniforms
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;
    float cnt;
    float vert;      // 1 = barra lateral (barrinhas deitadas)
    vec4 ink;
    vec4 l0; vec4 l1; vec4 l2; vec4 l3; vec4 l4; vec4 l5; vec4 l6; vec4 l7;   // niveis 0..16
};

float lvl(int i) {
    int q = i / 4, r = i - q * 4;
    vec4 v = q == 0 ? l0 : q == 1 ? l1 : q == 2 ? l2 : q == 3 ? l3 : q == 4 ? l4 : q == 5 ? l5 : q == 6 ? l6 : l7;
    return r == 0 ? v.x : r == 1 ? v.y : r == 2 ? v.z : v.w;
}

void main() {
    vec2 p = qt_TexCoord0 * res;
    if (vert > 0.5) p = p.yx;                       // ao longo = x, atravessado = y
    float across = vert > 0.5 ? res.x : res.y;
    int i = int(floor(p.x / 4.0));
    if (i < 0 || float(i) >= cnt) { fragColor = vec4(0.0); return; }
    float len = 2.0 + lvl(i);                       // 2 a 18 px
    vec2 c = vec2(float(i) * 4.0 + 1.25, across * 0.5);
    vec2 h = vec2(1.25, len * 0.5);
    vec2 q = abs(p - c) - h + vec2(1.25);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 1.25;
    float a = clamp(0.5 - d, 0.0, 1.0) * ink.a * qt_Opacity;
    fragColor = vec4(ink.rgb * a, a);
}
