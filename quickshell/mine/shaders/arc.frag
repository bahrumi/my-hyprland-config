#version 440
// arco de progresso (trilha + valor, pontas redondas) com antialias analitico: o ArcRing.qml so troca uniforms
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;       // tamanho do item (px)
    float a0;       // inicio (rad, a partir de +x, sentido horario como no Canvas)
    float span;     // abertura da trilha (rad; 2*pi = anel inteiro)
    float value;    // 0..1
    float thick;    // espessura (px)
    vec4 track;
    vec4 ink;
};

// distancia ate um arco de raio ra e meia espessura rb, centrado no angulo m com meia abertura h (sdArc da Inigo Quilez)
float sdArc(vec2 p, float m, float h, float ra, float rb) {
    float t = 1.5707963 - m, c = cos(t), s = sin(t);
    p = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
    vec2 sc = vec2(sin(h), cos(h));
    p.x = abs(p.x);
    return ((sc.y * p.x > sc.x * p.y) ? length(p - sc * ra) : abs(length(p) - ra)) - rb;
}

void main() {
    vec2 p = qt_TexCoord0 * res - res * 0.5;
    float rb = thick * 0.5, ra = min(res.x, res.y) * 0.5 - rb - 1.0;
    float ct = clamp(0.5 - sdArc(p, a0 + span * 0.5, span * 0.5, ra, rb), 0.0, 1.0);
    float v = clamp(value, 0.0, 1.0);
    float cv = v > 0.0005 ? clamp(0.5 - sdArc(p, a0 + span * v * 0.5, span * v * 0.5, ra, rb), 0.0, 1.0) : 0.0;
    vec4 col = vec4(track.rgb * track.a, track.a) * ct;
    vec4 fg = vec4(ink.rgb * ink.a, ink.a) * cv;
    fragColor = (fg + col * (1.0 - fg.a)) * qt_Opacity;
}
