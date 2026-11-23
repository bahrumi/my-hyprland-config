#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float aspect;
    float seed;
    vec4 glow;
};
layout(binding = 1) uniform sampler2D src1;
layout(binding = 2) uniform sampler2D src2;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453); }
vec4 A(vec2 uv) { return texture(src1, clamp(uv, 0.0, 1.0)); }
vec4 B(vec2 uv) { return texture(src2, clamp(uv, 0.0, 1.0)); }

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 k = vec2(aspect, 1.0);
    float cells = 9.0;
    vec2 g = uv * k * cells;
    vec2 id = floor(g), f = fract(g) - 0.5;
    // as bolhas abrem numa onda do centro para fora (com um pouco de acaso), nao salpicadas pela tela
    float dist = length((id + 0.5) / cells - k * 0.5) / (0.5 * length(k));
    float t = clamp((progress - dist * 0.45 - hash(id) * 0.12) / 0.43, 0.0, 1.0);
    t = 1.0 - pow(1.0 - t, 3.0);                    // abre rapido e assenta
    float lf = length(f), w = fwidth(lf);
    float r = t * (0.72 + 2.0 * w);                 // passa da meia diagonal da celula: fecha tudo
    float m = 1.0 - smoothstep(r - w, r, lf);       // borda macia de um pixel
    // dentro da bolha a imagem nova chega de um pouco mais perto
    vec4 c = mix(A(uv), B(0.5 + (uv - 0.5) * (0.96 + 0.04 * progress)), m);
    c.rgb += glow.rgb * (1.0 - smoothstep(0.0, 2.0 * w + 0.02, abs(lf - r))) * t * (1.0 - t) * glow.a;   // anel de luz
    fragColor = c * qt_Opacity;
}
