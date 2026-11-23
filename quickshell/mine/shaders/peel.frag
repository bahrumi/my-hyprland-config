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
vec4 A(vec2 uv) { return texture(src1, clamp(uv, 0.0, 1.0)); }
vec4 B(vec2 uv) { return texture(src2, clamp(uv, 0.0, 1.0)); }

// folha enrolando a partir do canto inferior direito: o rolo atravessa a tela e leva a imagem antiga (com a parte solta
// deitada por cima, uma faixa enorme de verso de papel cobria a tela)
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 k = vec2(aspect, 1.0);
    vec2 P = uv * k;
    vec2 C = k;                                     // canto onde a folha comeca a soltar
    vec2 n = normalize(vec2(-1.0, -0.55));          // para onde a dobra anda
    float len = dot(-C, n);                         // extensao da tela nessa direcao
    const float R = 0.075;                          // raio do rolo
    const float PI = 3.14159265;
    float L = progress * (len + R + 0.15);          // posicao da dobra (no fim, ate a sombra saiu da tela)
    float u = dot(P - C, n);
    float x = u - L;                                // > 0: folha deitada; < 0: ja soltou
    vec3 paper = vec3(0.94, 0.94, 0.96);
    vec4 col;
    // ponto da folha original a uma distancia s da dobra (u = L - s); existe se nao passou do canto (L - s >= 0)
    #define ORIG(s) ((P + n * (L - (s) - u)) / k)
    if (x < 0.0 && x > -R && L - R * (PI - asin(-x / R)) >= 0.0) {
        // metade de cima do rolo (verso): mais clara no alto
        float ph = PI - asin(-x / R);
        col = vec4(mix(A(ORIG(R * ph)).rgb * 0.9, paper, 0.55) * (0.62 + 0.38 * -cos(ph)), 1.0);
    } else if (x < 0.0 && x > -R && L - R * asin(-x / R) >= 0.0) {
        // metade de baixo do rolo (frente da imagem, vista por dentro)
        float ph = asin(-x / R);
        col = A(ORIG(R * ph));
        col.rgb *= 0.55 + 0.45 * cos(ph);
    } else if (x >= 0.0) {
        col = A(uv);
    } else {
        col = B(uv);
        col.rgb *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, R + 0.12, -x));   // sombra do rolo sobre a nova
    }
    fragColor = col * qt_Opacity;
}
