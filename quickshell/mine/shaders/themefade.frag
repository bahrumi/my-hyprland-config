#version 440
// Troca de tema sem tranco (FadeLayer.qml): mistura a foto das cores antigas (old) com o conteudo ao vivo, ja nas cores
// novas (source, a camada da janela). As duas texturas sao pre-multiplicadas: misturar direto mantem o vidro certo
// (uma foto por cima com opacidade somaria os alfas e o vidro escureceria na hora da troca).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float k;        // 0 = so a foto, 1 = so o conteudo ao vivo
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D old;
void main() {
    fragColor = mix(texture(old, qt_TexCoord0), texture(source, qt_TexCoord0), k) * qt_Opacity;
}
