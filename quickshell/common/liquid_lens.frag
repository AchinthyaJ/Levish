#version 440

// Real refractive Liquid Glass lens shader for the RangeSlider thumb (and droplet lenses).
// Samples `source` (the track & accent fill captured by ShaderEffectSource), bends coordinates
// radially along the capsule rim with subtle chromatic dispersion, and draws a crisp 1px
// dual-lobe specular Fresnel rim.
//
// Compile with: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" -o liquid_lens.frag.qsb liquid_lens.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;         // lens size in px
    float radius;      // corner radius in px
    vec2 sourceSize;   // captured track texture size in px
    vec2 lensPos;      // top-left of lens inside source in px
    vec4 tint;         // glass tint color
    float refraction;  // optical bend strength (px)
    float dispersion;  // chromatic aberration strength
};

layout(binding = 1) uniform sampler2D source;

float sdRoundRectWithGrad(vec2 p, vec2 halfSize, float r, out vec2 grad) {
    vec2 q = abs(p) - halfSize + vec2(r);
    vec2 sgn = vec2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
    if (q.x > 0.0 && q.y > 0.0) {
        float l = length(q);
        grad = l > 0.0001 ? sgn * (q / l) : sgn * 0.70710678;
        return l - r;
    }
    if (q.x > q.y) {
        grad = vec2(sgn.x, 0.0);
        return q.x - r;
    }
    grad = vec2(0.0, sgn.y);
    return q.y - r;
}

void main() {
    vec2 halfSize = size * 0.5;
    float r = min(radius, min(halfSize.x, halfSize.y));
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    vec2 grad;
    float d = sdRoundRectWithGrad(p, halfSize, r, grad);
    float depth = -d;

    float inside = smoothstep(-0.5, 0.65, depth);
    if (inside <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    // Normal pointing outward near the rim; stronger bend closer to the edge (curved meniscus)
    float rimFactor = pow(1.0 - smoothstep(0.0, min(halfSize.x, halfSize.y), depth), 1.8);
    vec2 basePx = lensPos + qt_TexCoord0 * size;
    vec2 safeSrc = max(sourceSize, vec2(1.0));

    // Radial magnification + rim bending + subtle RGB dispersion
    vec2 bendOffset = -grad * refraction * rimFactor;
    vec2 uvG = clamp((basePx + bendOffset) / safeSrc, 0.0, 1.0);
    vec4 colG = texture(source, uvG);
    vec3 refracted;
    if (dispersion > 0.001) {
        vec2 uvR = clamp((basePx + bendOffset * (1.0 + dispersion)) / safeSrc, 0.0, 1.0);
        vec2 uvB = clamp((basePx + bendOffset * (1.0 - dispersion)) / safeSrc, 0.0, 1.0);
        refracted = vec3(texture(source, uvR).r, colG.g, texture(source, uvB).b);
    } else {
        refracted = colG.rgb;
    }
    float bgAlpha = colG.a;

    // Subtle glass body tint (very low so the bent track & fill shine cleanly through)
    vec3 glassCol = mix(refracted, tint.rgb, tint.a);
    float bodyA = max(bgAlpha, tint.a);

    // Crisp 1px dual-lobe specular Fresnel rim (top-left bright + bottom-right counter-glint)
    float cosA = dot(grad, normalize(vec2(-0.707, -0.707)));
    float rimSpec = (1.0 - smoothstep(0.0, 0.85, abs(depth - 0.6)))
                  * (0.16 + 0.84 * pow(clamp(cosA * 0.5 + 0.5, 0.0, 1.0), 2.0)
                          + 0.35 * pow(clamp(-cosA * 0.5 + 0.5, 0.0, 1.0), 3.0));
    float topGlint = smoothstep(0.55, 1.0, cosA) * (1.0 - smoothstep(0.5, 6.0, depth)) * 0.14;

    vec3 finalRgb = glassCol + vec3(1.0) * (rimSpec * 0.48 + topGlint);
    float finalA = clamp(max(bodyA, rimSpec * 0.55 + topGlint) * inside, 0.0, 1.0);

    fragColor = vec4(finalRgb * finalA, finalA) * qt_Opacity;
}
