#version 440

// Liquid Glass panel open/close warp shader.
// Sweeps a refractive meniscus pressure wave from the bar anchor point across the panel
// while opening (convex swell + RGB chromatic dispersion + specular crest glint), and
// pinches inward toward the anchor while closing (liquid suction back into the bar).
//
// Compile with: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" -o panel_warp.frag.qsb panel_warp.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 anchor;
    float wave;
    float warp;
    vec4 ink;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = size.x / max(size.y, 1.0);
    vec2 delta = uv - anchor;
    vec2 metric = vec2(delta.x * aspect, delta.y);
    float dist = length(metric);
    vec2 dir = dist > 0.0001 ? normalize(delta) : vec2(0.0, 1.0);

    vec2 uvR = uv;
    vec2 uvG = uv;
    vec2 uvB = uv;
    float crest = 0.0;
    float halo = 0.0;

    if (warp > 0.0005) {
        // Opening: expanding liquid pressure ring + outward meniscus swell
        float ring = exp(-pow((dist - wave) / 0.20, 2.0));
        float belly = sin(clamp(dist, 0.0, 1.0) * 3.14159) * 0.45;
        vec2 offset = dir * (ring * 0.048 + belly * 0.016) * warp;
        // Subtle inward pinch right at the anchor neck while pouring out
        float neck = exp(-dist * 5.0) * warp * 0.018;
        offset -= vec2(delta.x, 0.0) * neck;

        uvR = clamp(uv - offset * 1.22, 0.0, 1.0);
        uvG = clamp(uv - offset, 0.0, 1.0);
        uvB = clamp(uv - offset * 0.78, 0.0, 1.0);
        crest = ring * warp;
        halo = exp(-pow((dist - (wave + 0.04)) / 0.09, 2.0)) * warp;
    } else if (warp < -0.0005) {
        // Closing: concave liquid suction pulling pixels back into the bar anchor
        float pull = -warp;
        float suction = (1.0 - smoothstep(0.0, 1.15, dist * 0.85)) * pull;
        vec2 offset = dir * suction * 0.068;
        offset.x += delta.x * (1.0 - clamp(delta.y, 0.0, 1.0)) * pull * 0.05;

        uvR = clamp(uv + offset * 1.18, 0.0, 1.0);
        uvG = clamp(uv + offset, 0.0, 1.0);
        uvB = clamp(uv + offset * 0.82, 0.0, 1.0);
        crest = exp(-pow((dist - wave) / 0.22, 2.0)) * pull * 0.7;
    }

    vec4 colR = texture(source, uvR);
    vec4 colG = texture(source, uvG);
    vec4 colB = texture(source, uvB);

    vec3 rgb = vec3(colR.r, colG.g, colB.b);
    float a = max(colG.a, max(colR.a, colB.a) * 0.85);

    // Caustic specular highlight riding the travelling liquid wave
    float glint = crest * 0.14 * a;
    // Soft shockwave halo around the outer edge during peak expansion
    float rimHalo = halo * (1.0 - smoothstep(0.0, 0.15, a)) * 0.07;

    vec3 outRgb = rgb + ink.rgb * (glint + rimHalo);
    float outA = clamp(a + rimHalo, 0.0, 1.0);

    fragColor = vec4(outRgb, outA) * qt_Opacity;
}
