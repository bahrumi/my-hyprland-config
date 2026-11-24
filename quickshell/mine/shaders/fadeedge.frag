#version 440
// Esmaece as pontas de uma lista que rola (no conteudo, nao por cima dele): uma faixa da cor do fundo por cima virava uma
// sombra sobre o vidro translucido
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float topF;     // 0..1: esmaece em cima
    float botF;     // 0..1: esmaece embaixo
    float len;      // altura em px
    float fadePx;   // tamanho da faixa
};
layout(binding = 1) uniform sampler2D source;
void main() {
    float y = qt_TexCoord0.y * len;
    float a = mix(1.0, smoothstep(0.0, fadePx, y), topF) * mix(1.0, smoothstep(0.0, fadePx, len - y), botF);
    fragColor = texture(source, qt_TexCoord0) * a * qt_Opacity;
}
