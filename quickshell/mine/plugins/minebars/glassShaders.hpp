// Portado do hyprglass (https://github.com/hyprnux/hyprglass, commit 5671438, src/Shaders.hpp): o programa do vidro (sem as
// variantes de borda de lente, luz de foco e geada; com a mascara das camadas e o contorno como variantes), o desfoque gaussiano
// e os passes do campo de contorno.
//
// BSD 3-Clause License
//
// Copyright (c) 2025, Jeremy Trufier
//
// Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following
// conditions are met:
//
// 1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
//
// 2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer
//    in the documentation and/or other materials provided with the distribution.
//
// 3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived
//    from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT
// NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL
// THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
// (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
// INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
// OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

#pragma once

#include <string>

namespace GlassShaders {

    // mine: a caixa do vidro e a caixa desenhada inteira (o glassBox do original vira fullSize) e a amostra cobre a mesma caixa
    // (sampleUV identidade). MINE_LAYER: a mascara pelo alfa da camada, desenhada junto por cima (o useMask do original, so o modo
    // alpha). MINE_CONTOUR: a borda segue o contorno desenhado (HYPRGLASS_FEATURE_CONTOUR). Os #define entram com variant()
    inline constexpr const char* GLASS = R"GLSL(
#version 300 es
precision highp float;

/*
 * Apple-style Liquid Glass Fragment Shader — Thick-glass refraction model (hyprglass)
 *
 *   - Center: flat surface -> clean frosted blur, no distortion
 *   - Edges: curved surface -> refraction pulls in content from beyond the boundary
 */

uniform sampler2D tex;
uniform vec2 fullSize;
uniform vec2 invFullSize;
uniform vec4 radii;            // top-left, top-right, bottom-right, bottom-left
uniform vec2 texUVOffset;      // box UV -> sample texture UV (the texture holds the box padded)
uniform vec2 texUVScale;

uniform float refractionStrength;
uniform float noiseStrength;
uniform float chromaticAberration;
uniform float fresnelStrength;
uniform float specularStrength;
uniform float glassOpacity;
uniform float edgeThickness;
uniform float invBezelWidthPx; // = 1.0 / (edgeThickness * minDim)
uniform vec3 tintColor;
uniform float tintAlpha;
uniform float lensDistortion;
uniform float lensMaxPx;       // = lensDistortion * minDim * 0.006
uniform float brightness;
uniform float contrast;
uniform float saturation;
uniform float vibrancy;
uniform float vibrancyDarkness;
uniform float adaptiveDim;
uniform float adaptiveBoost;
uniform float roundingPower;
uniform float invRoundingPower;
uniform float refractionFlow;
uniform float refractionSpread;
uniform float fresnelTint;
uniform float bevelStrength;
uniform float bevelSize;
uniform float monitorScale;
uniform vec3 fresnelColor;
uniform float fresnelColorAlpha;
uniform vec3 bevelColor;
uniform float bevelColorAlpha;
uniform float bevelTint;
uniform float bevelAngle;
uniform float bevelShadow;
uniform float specularAngle;
uniform vec4 validUV;      // mine: a parte da amostra com pixels (fora dela, perto da borda da tela, e preto)
uniform vec4 barInsetPx;   // mine, janelas: topo, direita, base, esquerda reservados pela barra (px da caixa)
uniform vec2 bodyBoost;    // mine, janelas: x multiplica a refracao e y a largura da borda que refrata, fora da faixa da barra

#ifdef MINE_LAYER
uniform sampler2D maskTex;     // a camada desenhada num buffer do tamanho do monitor: o alfa e a mascara
uniform vec2 maskUVOffset;     // UV da caixa -> UV desse buffer
uniform vec2 maskUVScale;
uniform float maskAlphaThreshold;
uniform float maskCoverage;    // o vidro entra nessa faixa de alfa acima do limiar (0 = corte seco)
#endif

#ifdef MINE_CONTOUR
uniform highp sampler2D contourTex; // r: distancia com sinal ao contorno em px (negativa dentro), gb: o gradiente
uniform vec2 contourUVScale;        // UV da caixa -> UV do campo
uniform float contourReferencePx;   // a borda e uma fracao disto, nao do lado menor da camada
uniform float contourReachPx;       // onde o campo acaba; os efeitos da borda somem antes
#endif

in vec2 v_texcoord;
layout(location = 0) out vec4 fragColor;

#ifdef MINE_MESH
in vec2 v_sampleUV; // mine, lampada magica: onde este ponto da malha esta na amostra (a tela de verdade, nao a caixa)
#endif

vec2 toTexUV(vec2 wuv) {
#ifdef MINE_MESH
    // o deslocamento na caixa do vidro (refracao, lente) vira deslocamento na amostra a partir do ponto da tela
    return v_sampleUV + (wuv - v_texcoord) * texUVScale;
#else
    return wuv * texUVScale + texUVOffset;
#endif
}

vec4 sampleBlurred(vec2 wuv) {
    return texture(tex, clamp(toTexUV(wuv), validUV.xy, validUV.zw));
}

// hash12 from "Hash without Sine" (Dave Hoskins)
float pixelHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float lpNorm(vec2 v, float p, float invP) {
    if (p == 2.0) return length(v);
    return pow(pow(abs(v.x), p) + pow(abs(v.y), p), invP);
}

float pickCornerRadius(vec2 p, vec4 cornerRadii) {
    float top    = p.x < 0.0 ? cornerRadii.x : cornerRadii.y;
    float bottom = p.x < 0.0 ? cornerRadii.w : cornerRadii.z;
    return p.y < 0.0 ? top : bottom;
}

float getRoundedBoxSDF(vec2 posPx, vec2 boxSizePx, vec4 cornerRadii) {
    vec2 p = posPx - boxSizePx * 0.5;
    vec2 halfSize = boxSizePx * 0.5;
    float r = pickCornerRadius(p, cornerRadii);
    float clampedR = min(r, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + clampedR;
    return min(max(q.x, q.y), 0.0) + lpNorm(max(q, 0.0), roundingPower, invRoundingPower) - clampedR;
}

float getCornerSDF(vec2 uv) {
    return getRoundedBoxSDF(uv * fullSize, fullSize, radii);
}

// crease-free edge distance: rounded contours that grow rounder inward (see the original for the derivation)
float getBevelSDF(vec2 uv) {
    vec2  H = fullSize * 0.5;
    float h = min(H.x, H.y);
    vec2  signedP = uv * fullSize - H;
    float r = min(pickCornerRadius(signedP, radii), h);
    vec2  p = abs(signedP);
    vec2  a = p - H + r;
    float d = min(r - a.x, r - a.y);
    float B = 4.0 * (a.x + a.y) - 2.0 * r;
    float C = dot(a, a) - r * r;
    float disc = B * B - 28.0 * C;
    if (disc >= 0.0) {
        float dc = (-B + sqrt(disc)) / 14.0;
        if (a.x + 2.0 * dc >= 0.0 && a.y + 2.0 * dc >= 0.0)
            d = dc;
    }
    vec2 s = p - H + h;
    return -max(d, h - length(max(s, 0.0)) - min(max(s.x, s.y), 0.0));
}

vec2 refractionDir(vec2 glassUV) {
    vec2 toCenterPx = (vec2(0.5) - glassUV) * fullSize;
    float len = length(toCenterPx);
    return len > 0.1 ? toCenterPx / len : vec2(0.0);
}

// edge-following field: points into the box, hugging each edge's normal
vec2 edgeDir(vec2 posPx) {
    vec2 halfSize = max(fullSize * 0.5, vec2(0.5));
    vec2 n = abs(posPx) / halfSize;
    vec2 g = sign(posPx) * pow(n, vec2(7.0)) / halfSize;
    float len = length(g);
    return len > 0.0 ? -g / len : vec2(0.0);
}

// clockwise angle in degrees, 0 = from the top (screen y grows downward)
vec2 lightDir(float angleDeg) {
    float a = radians(angleDeg);
    return vec2(sin(a), -cos(a));
}

vec2 sdfOutwardNormal(vec2 uv) {
    vec2 h = vec2(1.0) / fullSize;
    vec2 grad = vec2(
        getCornerSDF(uv + vec2(h.x, 0.0)) - getCornerSDF(uv - vec2(h.x, 0.0)),
        getCornerSDF(uv + vec2(0.0, h.y)) - getCornerSDF(uv - vec2(0.0, h.y))
    );
    float len = length(grad);
    return len > 0.0 ? grad / len : vec2(0.0, -1.0);
}

void main() {
    vec2 uv = v_texcoord;

#ifdef MINE_LAYER
    // glass only where the layer has visible content; under the threshold the content is drawn without glass
    vec4  surfacePixel = texture(maskTex, clamp(uv * maskUVScale + maskUVOffset, 0.001, 0.999));
    float maskRamp     = 1.0;
    if (surfacePixel.a < maskAlphaThreshold) { fragColor = surfacePixel; return; }
    if (maskCoverage > 0.0) {
        float t  = clamp((surfacePixel.a - maskAlphaThreshold) / maskCoverage, 0.0, 1.0);
        maskRamp = t * t * (3.0 - 2.0 * t);
    }
#endif

#ifdef MINE_CONTOUR
    // the traced outline replaces the box: the mask above already cuts, the outline only shapes the edge
    vec4  contourSample  = texture(contourTex, uv * contourUVScale);
    float cornerSdf      = contourSample.r;
    float cornerAlpha    = 1.0;
    float contourGradLen = length(contourSample.gb);
    vec2  contourOutward = contourGradLen > 0.05 ? contourSample.gb / contourGradLen : vec2(0.0);
#else
    float cornerSdf   = getCornerSDF(uv);
    float cornerAlpha = 1.0 - smoothstep(-1.5, 0.5, cornerSdf);
#endif

#ifdef MINE_LAYER
    if (cornerAlpha < 0.001) { fragColor = surfacePixel; return; }
#else
    if (cornerSdf > 0.0) discard;
    if (cornerAlpha < 0.001) discard;
#endif

    vec2  glassUV      = uv;
#ifdef MINE_CONTOUR
    float minDim       = contourReferencePx;
#else
    float minDim       = min(fullSize.x, fullSize.y);
#endif
    float bezelWidthPx = max(edgeThickness * minDim, 1e-4);

    // edge proximity: 1 at the boundary, exponential decay inward
#ifdef MINE_CONTOUR
    // the field is smoothed (no corner seam) and ends at its reach: the effects reach zero before it
    float bevelSdf      = cornerSdf;
    float edgeProximity = min(exp(bevelSdf * invBezelWidthPx), 1.0) * (1.0 - smoothstep(0.5 * contourReachPx, contourReachPx, -bevelSdf));
    vec2  inwardDir     = -contourOutward;
#else
    float bevelSdf      = roundingPower == 2.0 ? getBevelSDF(uv) : cornerSdf;
    float edgeProximity = min(exp(bevelSdf * invBezelWidthPx), 1.0);
    vec2  inwardDir     = refractionDir(glassUV);
    vec2  posPx         = (glassUV - 0.5) * fullSize;
#endif

    // mine: o corpo das janelas refrata mais longe e mais forte; a faixa da barra (e as camadas) fica com o pomme
    float bodyZone = 0.0;
#ifndef MINE_CONTOUR
    if (bodyBoost.x != 1.0 || bodyBoost.y != 1.0) {
        vec2  p = glassUV * fullSize;
        float d = 1e6;
        if (barInsetPx.x > 0.0) d = min(d, p.y - barInsetPx.x);
        if (barInsetPx.y > 0.0) d = min(d, fullSize.x - barInsetPx.y - p.x);
        if (barInsetPx.z > 0.0) d = min(d, fullSize.y - barInsetPx.z - p.y);
        if (barInsetPx.w > 0.0) d = min(d, p.x - barInsetPx.w);
        bodyZone = smoothstep(0.0, 8.0, d);
    }
#endif
    float lensProximity = bodyZone > 0.0 ? min(exp(bevelSdf * invBezelWidthPx / mix(1.0, bodyBoost.y, bodyZone)), 1.0) : edgeProximity;

    // edge refraction: the sampling UV moves inward at the edges, like the curved edge of a thick slab
    float refractionPx = refractionStrength * 50.0 * mix(1.0, bodyBoost.x, bodyZone);
    float lensFalloff  = lensProximity;
    if (refractionSpread < 0.999) {
        float depth      = -bevelSdf;
        float tailWindow = 1.0 - smoothstep(1.5 * bezelWidthPx, 3.0 * bezelWidthPx, depth);
        lensFalloff      = mix(lensProximity * tailWindow, lensProximity, refractionSpread);
    }
    float refractionMag = lensFalloff * refractionPx;
    vec2  dir           = inwardDir;
#ifndef MINE_CONTOUR   // a traced outline already pulls along each edge's own normal
    if (refractionFlow > 0.001) {
        vec2  mixedDir = mix(inwardDir, edgeDir(posPx), refractionFlow);
        float mixedLen = length(mixedDir);
        dir            = mixedLen > 0.0001 ? mixedDir / mixedLen : inwardDir;
    }
#endif
    vec2 baseOffset = dir * refractionMag * invFullSize;

    float chromaSpread = chromaticAberration * 0.35;
    vec2  offsetR      = baseOffset * (1.0 - chromaSpread);
    vec2  offsetG      = baseOffset;
    vec2  offsetB      = baseOffset * (1.0 + chromaSpread);

    // center dome lens
    vec2 domeUV = vec2(0.0);
#ifndef MINE_CONTOUR   // a dome needs one centre: a traced outline has one per card
    if (lensDistortion > 0.001) {
        vec2 c     = (glassUV - 0.5) * 2.0;
        vec2 dGrad = vec2(-4.0 * c.x * (1.0 - c.y * c.y), -4.0 * c.y * (1.0 - c.x * c.x));
        domeUV     = dGrad * lensMaxPx * (1.0 - edgeProximity) * invFullSize;
    }
#endif

    vec3 color;
    vec2 uvR = uv + offsetR + domeUV;
    vec2 uvG = uv + offsetG + domeUV;
    vec2 uvB = uv + offsetB + domeUV;
    if (chromaticAberration > 0.001 && edgeProximity > 0.01) {
        color.r = sampleBlurred(uvR).r;
        color.g = sampleBlurred(uvG).g;
        color.b = sampleBlurred(uvB).b;
    } else {
        color = sampleBlurred(uvG).rgb;
    }

    // frosted tint (per-theme tone mapping)
    float blurredLum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color = mix(vec3(blurredLum), color, saturation);
    float lumCurve = smoothstep(0.25, 0.55, blurredLum);
    color *= brightness * (1.0 - adaptiveDim * lumCurve);
    color += vec3(adaptiveBoost * (1.0 - lumCurve) * 0.5);
    color = mix(vec3(0.5), color, contrast);
    float currentLum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float sat        = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
    float darkFactor = 1.0 - vibrancyDarkness * (1.0 - blurredLum);
    color = mix(vec3(currentLum), color, 1.0 + vibrancy * sat * darkFactor);

    color = mix(color, tintColor, tintAlpha);

    vec3 tintSource = color;

    if (noiseStrength > 0.001)
        color += (pixelHash(floor(uv * fullSize)) - 0.5) * noiseStrength * 0.1;

    // bevel: thin lit line hugging the edge, brightest on the side facing the light
    if (bevelStrength > 0.001) {
        float sizePx = max(bevelSize * monitorScale, 1.0);
        float core   = 0.25 * sizePx;
        float tail   = sizePx;
        float ring   = (1.0 - smoothstep(-core, 0.0, cornerSdf)) * smoothstep(-tail, -core, cornerSdf);
#ifdef MINE_CONTOUR
        float facing = clamp(dot(contourOutward, lightDir(bevelAngle)) * 0.5 + 0.5, 0.0, 1.0);
#else
        float facing = clamp(dot(sdfOutwardNormal(uv), lightDir(bevelAngle)) * 0.5 + 0.5, 0.0, 1.0);
#endif

        vec3 bevelLight = vec3(1.0);
        if (bevelColorAlpha > 0.001) bevelLight = mix(vec3(1.0), bevelColor, bevelColorAlpha);
        if (bevelTint > 0.001) {
            float maxC = max(max(tintSource.r, tintSource.g), tintSource.b);
            bevelLight = mix(bevelLight, maxC > 0.001 ? tintSource / maxC : vec3(1.0), bevelTint);
        }

        float bevelLit  = ring * facing * bevelStrength;
        float bevelDark = bevelShadow > 0.001 ? ring * (1.0 - facing) * bevelShadow : 0.0;
        color      = mix(mix(color, bevelLight, bevelLit), vec3(0.0), bevelDark);
        tintSource = mix(mix(tintSource, bevelLight, bevelLit), vec3(0.0), bevelDark);
    }

    // fresnel rim glow
    if (fresnelStrength > 0.001) {
        float fresnel      = edgeProximity * edgeProximity * fresnelStrength * 0.15;
        vec3  fresnelLight = vec3(1.0);
        if (fresnelColorAlpha > 0.001) fresnelLight = mix(vec3(1.0), fresnelColor, fresnelColorAlpha);
        if (fresnelTint > 0.001) {
            float maxC   = max(max(tintSource.r, tintSource.g), tintSource.b);
            fresnelLight = mix(fresnelLight, maxC > 0.001 ? tintSource / maxC : vec3(1.0), fresnelTint);
        }
        color += fresnelLight * fresnel;
    }

    // specular: subtle top highlight
    if (specularStrength > 0.001) {
#ifdef MINE_CONTOUR
        // the edge facing the light, like the top of a box at angle 0
        float specT = clamp(0.5 + 0.5 * dot(contourOutward, lightDir(specularAngle)), 0.0, 1.0);
#else
        float specT = max(1.0 - glassUV.y, 0.0);
        if (abs(specularAngle) > 0.001) {
            vec2 L = lightDir(specularAngle);
            specT  = clamp(0.5 + dot(glassUV - 0.5, L), 0.0, 1.0);
        }
#endif
        float topBias = pow(specT, 2.0);
        color += vec3(1.0, 0.99, 0.97) * topBias * edgeProximity * edgeProximity * specularStrength * 0.08;
    }

    // inner shadow (bottom rim), 6%
    {
#ifdef MINE_CONTOUR
        // the edge facing away from the light: 1 at the bottom, a quarter at the sides
        float bottomBias = pow(0.5 + 0.5 * contourOutward.y, 2.0);
#else
        float bottomBias = pow(max(glassUV.y, 0.0), 2.0);
#endif
        color *= 1.0 - bottomBias * edgeProximity * edgeProximity * 0.06;
    }

    // float framebuffers store unbounded values and the glass re-samples its own output
    color = clamp(color, 0.0, 1.0);
#ifdef MINE_LAYER
    float glassA = clamp(glassOpacity * cornerAlpha * maskRamp, 0.0, 1.0);
    // the layer's own render (premultiplied) over the glass, in one pass
    float surfA   = surfacePixel.a;
    vec3  surfRGB = surfA > 0.001 ? surfacePixel.rgb / surfA : vec3(0.0);
    float compA   = surfA + glassA * (1.0 - surfA);
    vec3  compRGB = compA > 0.001 ? (surfRGB * surfA + color * glassA * (1.0 - surfA)) / compA : vec3(0.0);
    fragColor     = vec4(compRGB * compA, compA);
#else
    float glassA = clamp(glassOpacity * cornerAlpha, 0.0, 1.0);

    // premultiplied: the window's own surface is drawn over it by Hyprland
    fragColor = vec4(color * glassA, glassA);
#endif
}
)GLSL";

    // o programa com os #define das variantes logo depois do #version (ShaderVariants.hpp do original)
    inline std::string variant(const char* base, bool layer, bool contour) {
        std::string source{base};
        if (!layer && !contour)
            return source;
        const auto END = source.find('\n', source.find("#version"));
        source.insert(END + 1, std::string(layer ? "#define MINE_LAYER 1\n" : "") + (contour ? "#define MINE_CONTOUR 1\n" : ""));
        return source;
    }

    // mine: o vertice da malha da lampada magica. pos: 0..1 na caixa de saida; texcoord: o ponto da caixa do vidro de onde ele veio;
    // sampleUV: o ponto da amostra (o fundo de verdade) sob ele
    inline constexpr const char* MESH_VERT = R"GLSL(
#version 300 es
precision highp float;
uniform mat3 proj;
in vec2 pos;
in vec2 texcoord;
in vec2 sampleUV;
out vec2 v_texcoord;
out vec2 v_sampleUV;
void main() {
    gl_Position = vec4(proj * vec3(pos, 1.0), 1.0);
    v_texcoord  = texcoord;
    v_sampleUV  = sampleUV;
}
)GLSL";

    inline constexpr const char* BLUR = R"GLSL(
#version 300 es
precision highp float;

uniform sampler2D tex;
uniform vec2 direction;   // (1/width, 0) horizontal, (0, 1/height) vertical
uniform float blurRadius; // kernel radius in pixels
uniform vec4 validUV;     // mine: so a parte com pixels entra no desfoque (o resto e preto)

in vec2 v_texcoord;
layout(location = 0) out vec4 fragColor;

void main() {
    float sigma     = max(blurRadius / 3.0, 0.001);
    float invSigma2 = -0.5 / (sigma * sigma);
    int   samples   = min(int(ceil(blurRadius)), 8);

    float w0          = 1.0;
    vec4  result      = clamp(texture(tex, clamp(v_texcoord, validUV.xy, validUV.zw)), 0.0, 1.0) * w0;
    float totalWeight = w0;

    // linear sampling: one bilinear fetch for each pair of taps
    for (int i = 1; i <= samples; i += 2) {
        float x1   = float(i);
        float x2   = float(i + 1);
        float w1   = exp(x1 * x1 * invSigma2);
        float w2   = (i + 1 <= samples) ? exp(x2 * x2 * invSigma2) : 0.0;
        float wSum = w1 + w2;
        if (wSum < 0.0001) continue;

        float offset = (x1 * w1 + x2 * w2) / wSum;
        result += clamp(texture(tex, clamp(v_texcoord + direction * offset, validUV.xy, validUV.zw)), 0.0, 1.0) * wSum;
        result += clamp(texture(tex, clamp(v_texcoord - direction * offset, validUV.xy, validUV.zw)), 0.0, 1.0) * wSum;
        totalWeight += 2.0 * wSum;
    }

    fragColor = result / totalWeight;
}
)GLSL";


    // ---- campo de contorno (Contour.hpp): seis passes a uma fracao do tamanho da camada, so quando o conteudo dela muda. O texel
    // (i, j) e a linha j do quadro, como em todo o resto ----

    // passe 1: quais texels ficam dentro do contorno; o comeco da transformada de distancia (r: distancia ao quadrado ate um texel
    // de fora, para os de dentro; g: o contrario), 0 nos do outro tipo e FAR onde nada e conhecido ainda
    inline constexpr const char* CONTOUR_SEED = R"GLSL(
#version 300 es
precision highp float;
precision highp sampler2D;

uniform sampler2D tex;       // the layer's own render, alpha is the mask
uniform vec2 boxOffsetPx;    // the layer box in that framebuffer
uniform vec2 boxSizePx;
uniform vec2 sourceSizePx;
uniform float divisor;       // framebuffer px per texel: 1, 2, 4 or 8
uniform float threshold;     // alpha at which the app's content counts

layout(location = 0) out vec4 fragColor;

const float FAR = 16384.0;

void main() {
    vec2 texel = floor(gl_FragCoord.xy);

    // mean alpha over the texel's block; a tap on the shared corner of 2x2 pixels averages them in hardware
    float taps    = max(divisor * 0.5, 1.0);
    float stepPx  = divisor > 1.5 ? 2.0 : 1.0;
    float startPx = divisor > 1.5 ? 1.0 : 0.5;
    float sum = 0.0;
    for (float j = 0.0; j < taps; j += 1.0) {
        for (float i = 0.0; i < taps; i += 1.0) {
            vec2 p = texel * divisor + vec2(startPx + i * stepPx, startPx + j * stepPx);
            // never past the box: outside it the layer's render is not cleared
            p = clamp(p, vec2(0.5), boxSizePx - 0.5);
            // past the monitor the layer is cut off: carry its edge on
            vec2 q = clamp(boxOffsetPx + p, vec2(0.5), sourceSizePx - 0.5);
            sum += texture(tex, q / sourceSizePx).a;
        }
    }

    bool inside = sum / (taps * taps) >= threshold;
    fragColor = vec4(inside ? FAR : 0.0, inside ? 0.0 : FAR, 0.0, 1.0);
}
)GLSL";

    // passes 2 e 3: a transformada de distancia euclidiana exata, um eixo por vez; o ultimo resolve a distancia com sinal em px
    inline constexpr const char* CONTOUR_EDT = R"GLSL(
#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform sampler2D tex;
uniform vec2 fieldSize;       // texels
uniform vec2 direction;       // (1, 0) or (0, 1)
uniform int reachTexels;
uniform int resolveSigned;    // 1 on the last pass
uniform float texelPx;        // framebuffer px per texel
uniform float reachPx;        // the signed distance is clamped to +-this

layout(location = 0) out vec4 fragColor;

const float FAR = 16384.0;

vec2 known(vec2 p) {
    if (p.x < 0.0 || p.y < 0.0 || p.x >= fieldSize.x || p.y >= fieldSize.y)
        return vec2(0.0, FAR);
    return texelFetch(tex, ivec2(p), 0).rg;
}

void main() {
    vec2 p = floor(gl_FragCoord.xy);
    vec2 best = known(p);
    for (int k = 1; k <= reachTexels; k++) {
        float offsetSq = float(k * k);
        if (offsetSq >= max(best.x, best.y)) break;
        vec2 step = direction * float(k);
        best = min(best, min(known(p + step), known(p - step)) + offsetSq);
    }

    if (resolveSigned == 1) {
        float signedPx = best.x > 0.0 ? -(sqrt(best.x) - 0.5) * texelPx
                                      :  (sqrt(best.y) - 0.5) * texelPx;
        fragColor = vec4(clamp(signedPx, -reachPx, reachPx), 0.0, 0.0, 1.0);
    } else {
        fragColor = vec4(best, 0.0, 1.0);
    }
}
)GLSL";

    // passes 4 e 5: gaussiano num eixo sobre a distancia com sinal; arredonda os vincos onde duas bordas se encontram
    inline constexpr const char* CONTOUR_SMOOTH = R"GLSL(
#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform sampler2D tex;
uniform vec2 fieldSize;
uniform vec2 direction;
uniform int radius;           // taps each side
uniform float negHalfInvSigmaSq;

layout(location = 0) out vec4 fragColor;

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    ivec2 last = ivec2(fieldSize) - 1;
    ivec2 axis = ivec2(direction);
    float sum = 0.0;
    float weights = 0.0;
    for (int k = -radius; k <= radius; k++) {
        float w = exp(float(k * k) * negHalfInvSigmaSq);
        sum += w * texelFetch(tex, clamp(p + axis * k, ivec2(0), last), 0).r;
        weights += w;
    }
    fragColor = vec4(sum / weights, 0.0, 0.0, 1.0);
}
)GLSL";

    // passe 6: o campo que o vidro le. r: a distancia com sinal, gb: o gradiente (para fora, quase unitario)
    inline constexpr const char* CONTOUR_PACK = R"GLSL(
#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform sampler2D tex;
uniform vec2 fieldSize;
uniform float texelPx;

layout(location = 0) out vec4 fragColor;

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    ivec2 last = ivec2(fieldSize) - 1;
    float centre = texelFetch(tex, p, 0).r;
    float left   = texelFetch(tex, clamp(p + ivec2(-1, 0), ivec2(0), last), 0).r;
    float right  = texelFetch(tex, clamp(p + ivec2(1, 0), ivec2(0), last), 0).r;
    float above  = texelFetch(tex, clamp(p + ivec2(0, -1), ivec2(0), last), 0).r;
    float below  = texelFetch(tex, clamp(p + ivec2(0, 1), ivec2(0), last), 0).r;
    fragColor = vec4(centre, vec2(right - left, below - above) / (2.0 * texelPx), 1.0);
}
)GLSL";
}
