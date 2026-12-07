#version 440
// Liquid Glass no estilo do preset "pomme" do hyprglass (hyprnux/hyprglass, src/Shaders.hpp + BuiltInPresets.hpp, BSD-3), a
// imitacao da Apple dele, portado para os vidros de dentro do app (as capsulas sobre o conteudo):
//   proximidade da borda = exp(-profundidade / bisel), bisel = 2.4% do menor lado (minimo 6 px aqui, capsulas sao pequenas);
//   refracao na borda puxando para dentro ao longo da normal (forca 2.0 -> 100 px nas janelas, proporcional ao tamanho aqui);
//   o fundo desfocado passa pelo tom do tema (escuro: brilho 1.1, contraste 0.9, tinta #1a1a1a a 29%; claro: brilho 0.8,
//   tinta branca a 42%); linha de bisel de 4 px so no lado da luz (315 graus), metade branca e metade na cor de tras (0.5);
//   Fresnel 0.1, especular 0.4 no alto e sombra interna de 6% embaixo, todos pelo quadrado da proximidade da borda.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 res;        // tamanho do efeito em px (vidro + pad dos dois lados)
    float pad;       // margem por fora para a sombra
    float rad;       // raio dos cantos
    float hasSrc;    // 1 = ha conteudo atras (as capsulas sobre a lista)
    float shadowA;   // sombra por fora
    float lightUi;   // 1 = tema claro
    vec4 srcRect;    // o retangulo do vidro na textura do conteudo (x, y, w, h normalizados)
    vec4 fill;       // sem conteudo atras: a cor do vidro sobre o desfoque do Hyprland, pre-multiplicada
};
layout(binding = 1) uniform sampler2D blurSrc;   // conteudo ja desfocado (MultiEffect da janela)

float sdBox(vec2 p, vec2 h, float r) { r = min(r, min(h.x, h.y)); vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

void main() {
    vec2 px = qt_TexCoord0 * res;
    vec2 h = res * 0.5 - vec2(pad);
    vec2 p = px - res * 0.5;
    float sdf = sdBox(p, h, rad);
    float cornerA = 1.0 - smoothstep(-1.5, 0.5, sdf);

    float sh = 0.0;
    if (shadowA > 0.0 && pad > 0.0) {
        float ds = max(sdBox(p - vec2(0.0, pad * 0.25), h, rad), 0.0);
        sh = shadowA * exp(-ds * ds / (pad * pad * 0.28));
    }
    if (cornerA < 0.001) { fragColor = vec4(0.0, 0.0, 0.0, sh) * qt_Opacity; return; }

    vec2 glassUV = (p + h) / (2.0 * h);
    float minDim = 2.0 * min(h.x, h.y);
    float bezelW = max(0.024 * minDim, 6.0);
    float prox = min(exp(sdf / bezelW), 1.0);                    // 1 na borda, cai para dentro
    // direcao para dentro que acompanha a normal de cada lado sem vinco nos cantos (edgeDir do hyprglass)
    vec2 n = abs(p) / max(h, vec2(0.5));
    vec2 gg = sign(p) * pow(n, vec2(7.0)) / max(h, vec2(0.5));
    vec2 inward = length(gg) > 0.0 ? -gg / length(gg) : vec2(0.0);
    // normal para fora na borda (para o lado da luz)
    vec2 e = vec2(0.75, 0.0);
    vec2 og = vec2(sdBox(p + e.xy, h, rad) - sdBox(p - e.xy, h, rad), sdBox(p + e.yx, h, rad) - sdBox(p - e.yx, h, rad));
    vec2 outward = length(og) > 0.0 ? og / length(og) : vec2(0.0, -1.0);

    vec3 color;
    float alpha;
    vec3 tintSource;
    if (hasSrc > 0.5) {
        float refrPx = 100.0 * clamp(minDim / 400.0, 0.15, 1.0);   // forca 2.0 do pomme, na escala do vidro
        vec2 off = inward * refrPx * prox;
        vec2 uv = srcRect.xy + (glassUV + off / (2.0 * h)) * srcRect.zw;
        vec4 s = texture(blurSrc, uv);
        // onde nao ha conteudo atras, o fundo da propria folha (a cor de base do vidro)
        vec4 bgp = s + fill * (1.0 - s.a);
        alpha = max(bgp.a, fill.a);
        color = bgp.rgb / max(bgp.a, 1e-4);
        // tom do tema (o pomme)
        float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
        color *= lightUi > 0.5 ? 0.8 : 1.1;
        color = mix(vec3(0.5), color, lightUi > 0.5 ? 1.0 : 0.9);
        color = mix(color, lightUi > 0.5 ? vec3(1.0) : vec3(0.102), lightUi > 0.5 ? 0.416 : 0.29);
        tintSource = color;
    } else {
        alpha = fill.a;
        color = fill.rgb / max(fill.a, 1e-4);
        tintSource = color;
    }

    // linha de bisel: 4 px, so no lado da luz (315 graus = alto a esquerda), metade na cor de tras
    float core = 0.6, tail = 2.5;   // mais fino que o pomme (4 px): o contorno chamava mais atencao que o vidro
    float ring = (1.0 - smoothstep(-core, 0.0, sdf)) * smoothstep(-tail, -core, sdf);
    float facing = clamp(dot(outward, vec2(-0.7071, -0.7071)) * 0.5 + 0.5, 0.0, 1.0);
    float maxC = max(max(tintSource.r, tintSource.g), tintSource.b);
    vec3 bevelLight = mix(vec3(1.0), maxC > 0.001 ? tintSource / maxC : vec3(1.0), 0.8);
    float lit = ring * facing * 0.18;
    color = mix(color, bevelLight, lit);
    alpha = max(alpha, lit);

    // Fresnel, especular no alto e sombra interna embaixo (pomme: 0.1, 0.4, 6%)
    float p2 = prox * prox;
    color += vec3(1.0) * p2 * 0.05 * 0.15;
    color += vec3(1.0, 0.99, 0.97) * pow(max(1.0 - glassUV.y, 0.0), 2.0) * p2 * 0.4 * 0.08;
    color *= 1.0 - pow(max(glassUV.y, 0.0), 2.0) * p2 * 0.06;
    color = clamp(color, 0.0, 1.0);

    float glassA = clamp(alpha * cornerA, 0.0, 1.0);
    vec4 glass = vec4(color * glassA, glassA);
    fragColor = (glass + vec4(0.0, 0.0, 0.0, sh) * (1.0 - glass.a)) * qt_Opacity;
}
