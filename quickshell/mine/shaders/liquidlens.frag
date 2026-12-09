#version 440
// Liquid Glass em QML (ui/LiquidLens.qml), para os cartoes e paineis da area de trabalho: o wallpaper desfocado (a mesma textura do estilo fosco) com a refracao da borda do
// preset "pomme" do hyprglass (hyprnux/hyprglass, BSD-3; o mesmo caminho de apps/files/shaders/liquid.frag), a tinta do cartao e a
// linha de luz na cor da paleta. Atras dos widgets so ha o wallpaper: o vidro feito aqui e o mesmo do compositor, sem custo nele e
// sem pegar no texto solto (relogio, data), que ficaria com vidro dentro das letras na camada do compositor
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 region;   // x, y, largura, altura do cartao dentro da textura desfocada (0..1)
    vec4 tint;     // cor do cartao (rgb) e quanto cobre (a)
    vec4 rim;      // cor da linha de luz (rgb) e forca (a)
    vec2 size;     // tamanho do cartao em pixels
    float radius;  // raio dos cantos em pixels
    float refr;    // refracao maxima na borda, em pixels
    vec2 texel;    // um texel da textura (0..1)
    float soft;    // desfoque leve, em texels (Configuracoes > Material > Desfoque)
};
layout(binding = 1) uniform sampler2D source;

// desfoque leve em 9 pontos: o vidro do compositor desfoca pouco, e a refracao so aparece num fundo com detalhe (a textura do fosco,
// desfocada ao maximo, apagava a refracao)
vec3 soft9(vec2 uv) {
    vec2 d = texel * soft;
    vec3 c = texture(source, uv).rgb * 0.25;
    c += (texture(source, uv + vec2(d.x, 0.0)).rgb + texture(source, uv - vec2(d.x, 0.0)).rgb
        + texture(source, uv + vec2(0.0, d.y)).rgb + texture(source, uv - vec2(0.0, d.y)).rgb) * 0.125;
    c += (texture(source, uv + d).rgb + texture(source, uv - d).rgb
        + texture(source, uv + vec2(d.x, -d.y)).rgb + texture(source, uv + vec2(-d.x, d.y)).rgb) * 0.0625;
    return c;
}

float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

void main() {
    vec2 h = size * 0.5;
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    float sdf = sdBox(p, h, radius);
    float cornerA = clamp(0.5 - sdf, 0.0, 1.0);   // borda suave de 1 px
    if (cornerA <= 0.0) { fragColor = vec4(0.0); return; }

    float minDim = min(size.x, size.y);
    float bezelW = max(0.05 * minDim, 7.0);
    float prox = min(exp(sdf / bezelW), 1.0);     // 1 na borda, cai para dentro
    // para dentro ao longo da normal de cada lado, sem vinco nos cantos (edgeDir do hyprglass)
    vec2 n = abs(p) / max(h, vec2(0.5));
    vec2 gg = sign(p) * pow(n, vec2(7.0)) / max(h, vec2(0.5));
    vec2 inward = length(gg) > 0.0 ? -gg / length(gg) : vec2(0.0);
    vec2 e = vec2(0.75, 0.0);
    vec2 og = vec2(sdBox(p + e.xy, h, radius) - sdBox(p - e.xy, h, radius), sdBox(p + e.yx, h, radius) - sdBox(p - e.yx, h, radius));
    vec2 outward = length(og) > 0.0 ? og / length(og) : vec2(0.0, -1.0);

    // a borda puxa o wallpaper de dentro, como uma placa grossa de vidro
    vec2 off = inward * refr * prox;
    vec2 uv = clamp(region.xy + (qt_TexCoord0 + off / size) * region.zw, vec2(0.001), vec2(0.999));
    vec3 c = soft9(uv);
    c = mix(c, tint.rgb, tint.a);

    // linha de luz fina so no lado da luz (alto a esquerda), na cor da paleta
    float ring = (1.0 - smoothstep(-0.6, 0.0, sdf)) * smoothstep(-2.5, -0.6, sdf);
    float facing = clamp(dot(outward, vec2(-0.7071, -0.7071)) * 0.5 + 0.5, 0.0, 1.0);
    c = mix(c, rim.rgb, ring * facing * rim.a);

    // Fresnel, especular no alto e sombra interna embaixo (pomme), pelo quadrado da proximidade da borda
    float p2 = prox * prox;
    c += vec3(1.0) * p2 * 0.0075;
    c += vec3(1.0, 0.99, 0.97) * pow(1.0 - qt_TexCoord0.y, 2.0) * p2 * 0.032;
    c *= 1.0 - pow(qt_TexCoord0.y, 2.0) * p2 * 0.06;
    c = clamp(c, 0.0, 1.0);
    fragColor = vec4(c * cornerA, cornerA) * qt_Opacity;
}
