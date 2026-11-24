#version 440
// Divisoria de vidro fosco: fio de luz vertical fraco com cintilos longos espalhados (os mesmos do Arquivos),
// mais fortes perto de cima, de onde vem a luz
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float len;      // comprimento em px
    float wid;      // largura do item em px (o fio fica no pixel da direita)
    vec4 col;       // cor da luz
    vec4 glint;     // cintilos: x comprimento, y espacamento, z forca, w deslocamento (px)
    float glintT;   // espessura dos cintilos (1 = a do fio de luz)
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
    float xr = (1.0 - qt_TexCoord0.x) * wid;                          // px a partir da direita
    float base = xr < 1.0 ? 0.07 : 0.0;
    float cg = clamp(glintT - (xr - 0.5), 0.0, 1.0);                  // cobertura do cintilo na espessura escolhida
    float a = clamp(base + 0.42 * glint.z * g * lit * cg, 0.0, 1.0) * col.a * qt_Opacity;
    fragColor = vec4(col.rgb * a, a);
}
