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
// gira d pelo angulo e aproxima (k < 1) antes de voltar para coordenadas de textura
vec2 twist(vec2 d, float ang, float k) {
    float s = sin(ang), c = cos(ang);
    return vec2(d.x * c - d.y * s, d.x * s + d.y * c) * k / vec2(aspect, 1.0) + 0.5;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 d = (uv - 0.5) * vec2(aspect, 1.0);
    // forca do giro: maxima no centro e zero antes dos cantos (a imagem girada nao sai da tela nem estica faixas)
    float f = 1.0 - smoothstep(0.0, 0.85, length(d));
    // uma volta inteira, sempre no mesmo sentido: o antigo gira de 0 a meia volta e o novo chega da outra meia volta ate parar.
    // Antes o giro ia e voltava (desenrolava ao trocar). Os dois se aproximam um pouco no meio, como passando pelo redemoinho
    const float T = 3.14159265;
    float p = progress;
    vec4 a = A(twist(d, T * p * f, 1.0 - 0.14 * p * f));
    vec4 b = B(twist(d, -T * (1.0 - p) * f, 1.0 - 0.14 * (1.0 - p) * f));
    fragColor = mix(a, b, smoothstep(0.32, 0.68, p)) * qt_Opacity;
}
