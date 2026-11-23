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
    vec2 g = (uv - 0.5) * vec2(aspect, 1.0);
    // o bloco cresce e volta sem degraus, ancorado no centro: a grade respira em vez de pular de tamanho
    float bell = sin(3.14159265 * progress);
    float c = 0.1 * pow(bell, 1.5);                 // lado do bloco (altura da tela = 1)
    if (c < 0.0015) {                               // menor que ~1,5 px: a imagem normal
        fragColor = mix(A(uv), B(uv), smoothstep(0.35, 0.65, progress)) * qt_Opacity;
        return;
    }
    vec2 id = floor(g / c);
    vec2 ctr = (id + 0.5) * c;
    vec2 f = g / c - id - 0.5;                      // -0.5..0.5 dentro do bloco
    // media de quatro pontos do bloco: a cor desliza suave quando a grade muda de tamanho (um ponto so piscava)
    vec2 o = vec2(0.25 * c);
    vec2 k = vec2(aspect, 1.0);
    vec2 s0 = (ctr - o) / k + 0.5, s1 = (ctr + vec2(o.x, -o.y)) / k + 0.5;
    vec2 s2 = (ctr + vec2(-o.x, o.y)) / k + 0.5, s3 = (ctr + o) / k + 0.5;
    vec4 a = (A(s0) + A(s1) + A(s2) + A(s3)) * 0.25;
    vec4 b = (B(s0) + B(s1) + B(s2) + B(s3)) * 0.25;
    // cada bloco vira na sua hora: uma onda do centro para fora, com um pouco de acaso
    float dist = length(ctr) / (0.5 * length(k));
    float tc = 0.32 + 0.3 * dist + 0.08 * (hash(id) - 0.5);
    vec4 col = mix(a, b, smoothstep(tc - 0.07, tc + 0.07, progress));
    // relevo leve na borda do bloco (mosaico), so enquanto os blocos estao grandes
    col.rgb *= 1.0 - 0.09 * bell * smoothstep(0.4, 0.5, max(abs(f.x), abs(f.y)));
    fragColor = col * qt_Opacity;
}
