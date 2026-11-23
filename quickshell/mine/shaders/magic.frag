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
    float N = 46.0;
    vec2 g = vec2(uv.x * aspect, uv.y) * N;
    vec2 id = floor(g), f = fract(g) - 0.5;
    // cada grao nasce como um ponto que cresce ate cobrir a celula (antes acendia um quadrado inteiro), em ordem
    // quase aleatoria com uma leve varredura diagonal
    float t = clamp((progress - hash(id) * 0.55 - (uv.x + uv.y) * 0.075) / 0.28, 0.0, 1.0);
    t = t * t * (3.0 - 2.0 * t);
    float lf = length(f), w = fwidth(lf);
    float r = t * (0.72 + 2.0 * w);                 // passa da meia diagonal mesmo com celulas pequenas
    float m = 1.0 - smoothstep(r - w, r, lf);       // 1 = nova
    vec4 c = mix(A(uv), B(uv), m);
    // estrelinha no nascimento do grao
    float spark = sin(t * 3.14159265);
    float star = max(0.0, 1.0 - (abs(f.x) * abs(f.y) * 60.0 + lf * 1.6));
    c.rgb += glow.rgb * spark * star * 0.9 * glow.a + vec3(pow(spark, 3.0) * star * 0.35);
    fragColor = c * qt_Opacity;
}
