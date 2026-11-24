#version 440
// Divisoria de vidro fosco: fio de luz vertical fraco com cintilos longos espalhados (os mesmos do Arquivos),
// mais fortes perto de cima, de onde vem a luz
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float len;      // comprimento em px
    vec4 col;       // cor da luz
    vec4 glint;     // cintilos: x comprimento, y espacamento, z forca, w deslocamento (px)
};
void main() {
    float t = qt_TexCoord0.y * len + glint.w;
    float sp = 120.0 * glint.y, c = floor(t / sp), g = 0.0;
    for (int i = -1; i <= 1; i++) {
        float k = c + float(i);
        float h1 = fract(sin(k * 127.1) * 43758.5453), h2 = fract(sin(k * 311.7) * 24634.6345);
        float x = (k + 0.2 + 0.6 * h1) * sp, w = (13.0 + 14.0 * h2) * glint.x;
        g = max(g, smoothstep(0.35, 1.0, h2) * exp(-(t - x) * (t - x) / (w * w)));
    }
    float lit = 0.45 + 0.55 * exp(-qt_TexCoord0.y * 2.0);
    float a = clamp(0.07 + 0.42 * glint.z * g * lit, 0.0, 1.0) * col.a * qt_Opacity;
    fragColor = vec4(col.rgb * a, a);
}
