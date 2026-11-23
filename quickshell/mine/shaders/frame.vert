#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 fill;
    vec2 res;
    vec4 clearBox;
};

void main() {
    // Cada linha da malha liga um canto externo ao interno. A quinta fecha o anel.
    float row = qt_MultiTexCoord0.y * 4.0;
    vec2 corner = vec2(row > 0.5 && row < 2.5, row > 1.5 && row < 3.5);
    vec2 pos = mix(corner * res, mix(clearBox.xy, clearBox.zw, corner), qt_MultiTexCoord0.x);
    qt_TexCoord0 = pos / max(res, vec2(1.0));
    gl_Position = qt_Matrix * vec4(pos, qt_Vertex.z, 1.0);
}
