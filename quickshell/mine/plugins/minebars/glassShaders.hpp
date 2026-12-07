// Portado do hyprglass (https://github.com/hyprnux/hyprglass, commit 5671438, src/Shaders.hpp): o programa padrao do vidro (sem
// as variantes de borda de lente, luz de foco, geada e contorno, e sem a mascara das camadas) e o desfoque gaussiano.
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

namespace GlassShaders {

    // mine: so janelas: a caixa do vidro e a caixa desenhada inteira (o glassBox do original vira fullSize) e a amostra cobre a
    // mesma caixa (sampleUV identidade)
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

in vec2 v_texcoord;
layout(location = 0) out vec4 fragColor;

vec2 toTexUV(vec2 wuv) {
    return wuv * texUVScale + texUVOffset;
}

vec4 sampleBlurred(vec2 wuv) {
    return texture(tex, clamp(toTexUV(wuv), 0.001, 0.999));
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

    float cornerSdf   = getCornerSDF(uv);
    float cornerAlpha = 1.0 - smoothstep(-1.5, 0.5, cornerSdf);
    if (cornerSdf > 0.0) discard;
    if (cornerAlpha < 0.001) discard;

    vec2  glassUV      = uv;
    float minDim       = min(fullSize.x, fullSize.y);
    float bezelWidthPx = max(edgeThickness * minDim, 1e-4);

    // edge proximity: 1 at the boundary, exponential decay inward
    float bevelSdf      = roundingPower == 2.0 ? getBevelSDF(uv) : cornerSdf;
    float edgeProximity = min(exp(bevelSdf * invBezelWidthPx), 1.0);
    vec2  inwardDir     = refractionDir(glassUV);
    vec2  posPx         = (glassUV - 0.5) * fullSize;

    // edge refraction: the sampling UV moves inward at the edges, like the curved edge of a thick slab
    float refractionPx = refractionStrength * 50.0;
    float lensFalloff  = edgeProximity;
    if (refractionSpread < 0.999) {
        float depth      = -bevelSdf;
        float tailWindow = 1.0 - smoothstep(1.5 * bezelWidthPx, 3.0 * bezelWidthPx, depth);
        lensFalloff      = mix(edgeProximity * tailWindow, edgeProximity, refractionSpread);
    }
    float refractionMag = lensFalloff * refractionPx;
    vec2  dir           = inwardDir;
    if (refractionFlow > 0.001) {
        vec2  mixedDir = mix(inwardDir, edgeDir(posPx), refractionFlow);
        float mixedLen = length(mixedDir);
        dir            = mixedLen > 0.0001 ? mixedDir / mixedLen : inwardDir;
    }
    vec2 baseOffset = dir * refractionMag * invFullSize;

    float chromaSpread = chromaticAberration * 0.35;
    vec2  offsetR      = baseOffset * (1.0 - chromaSpread);
    vec2  offsetG      = baseOffset;
    vec2  offsetB      = baseOffset * (1.0 + chromaSpread);

    // center dome lens
    vec2 domeUV = vec2(0.0);
    if (lensDistortion > 0.001) {
        vec2 c     = (glassUV - 0.5) * 2.0;
        vec2 dGrad = vec2(-4.0 * c.x * (1.0 - c.y * c.y), -4.0 * c.y * (1.0 - c.x * c.x));
        domeUV     = dGrad * lensMaxPx * (1.0 - edgeProximity) * invFullSize;
    }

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
        float facing = clamp(dot(sdfOutwardNormal(uv), lightDir(bevelAngle)) * 0.5 + 0.5, 0.0, 1.0);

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
        float specT = max(1.0 - glassUV.y, 0.0);
        if (abs(specularAngle) > 0.001) {
            vec2 L = lightDir(specularAngle);
            specT  = clamp(0.5 + dot(glassUV - 0.5, L), 0.0, 1.0);
        }
        float topBias = pow(specT, 2.0);
        color += vec3(1.0, 0.99, 0.97) * topBias * edgeProximity * edgeProximity * specularStrength * 0.08;
    }

    // inner shadow (bottom rim), 6%
    {
        float bottomBias = pow(max(glassUV.y, 0.0), 2.0);
        color *= 1.0 - bottomBias * edgeProximity * edgeProximity * 0.06;
    }

    // float framebuffers store unbounded values and the glass re-samples its own output
    color = clamp(color, 0.0, 1.0);
    float glassA = clamp(glassOpacity * cornerAlpha, 0.0, 1.0);

    // premultiplied: the window's own surface is drawn over it by Hyprland
    fragColor = vec4(color * glassA, glassA);
}
)GLSL";

    inline constexpr const char* BLUR = R"GLSL(
#version 300 es
precision highp float;

uniform sampler2D tex;
uniform vec2 direction;   // (1/width, 0) horizontal, (0, 1/height) vertical
uniform float blurRadius; // kernel radius in pixels

in vec2 v_texcoord;
layout(location = 0) out vec4 fragColor;

void main() {
    float sigma     = max(blurRadius / 3.0, 0.001);
    float invSigma2 = -0.5 / (sigma * sigma);
    int   samples   = min(int(ceil(blurRadius)), 16);   // mine: 8 cortava o gaussiano (caixa: linhas no fundo)

    float w0          = 1.0;
    vec4  result      = clamp(texture(tex, v_texcoord), 0.0, 1.0) * w0;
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
        result += clamp(texture(tex, v_texcoord + direction * offset), 0.0, 1.0) * wSum;
        result += clamp(texture(tex, v_texcoord - direction * offset), 0.0, 1.0) * wSum;
        totalWeight += 2.0 * wSum;
    }

    fragColor = result / totalWeight;
}
)GLSL";

}
