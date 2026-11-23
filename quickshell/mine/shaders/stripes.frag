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

void main() {
    vec2 uv = qt_TexCoord0;
    float n = 10.0;
    float i = floor(uv.y * n);
    float dir = mod(i, 2.0) < 1.0 ? 1.0 : -1.0;     // as listras entram de lados alternados
    float t = clamp((progress - i / n * 0.28) / 0.72, 0.0, 1.0);
    t = t * t * (3.0 - 2.0 * t);
    float x = dir > 0.0 ? uv.x : 1.0 - uv.x;        // 0 = lado de onde a listra vem
    float front = t * 1.02 - 0.01;
    float m = 1.0 - smoothstep(front - 0.004, front + 0.004, x);   // borda suave (a de degrau serrilhava)
    // a nova entra deslizando junto com a listra e para no lugar quando ela fecha; a antiga recua um pouco
    vec4 b = B(uv + vec2(dir * (1.0 - t) * 0.18, 0.0));
    vec4 a = A(uv - vec2(dir * t * 0.05, 0.0));
    a.rgb *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.05, x - front)) * smoothstep(0.0, 0.05, t);   // sombra da borda
    fragColor = mix(a, b, m) * qt_Opacity;
}
