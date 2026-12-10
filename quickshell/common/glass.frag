#version 440

// Apple-style Liquid Glass edge shader:
//   - Razor-thin ~1.1px crisp edge (never a thick 4px blurry border).
//   - Dual-lobe specular rim: bright catchlight facing `lightAngle` + softer counter-reflection
//     on the opposite diagonal arc, fading cleanly to near-zero along the side tangents.
//   - Subtle curved-glass inner sheen strictly on the lit corner arc.
// Output is premultiplied.
//
// Compile with: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" -o glass.frag.qsb glass.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float radius;
    vec4 ink;
    float rimStrength;
    float sheenStrength;
    float lightAngle;
    float boost;
};

float sdRoundRect(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + vec2(r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    float r = min(radius, min(size.x, size.y) * 0.5);
    float d = sdRoundRect(p, size * 0.5, r);
    float depth = -d;

    float inside = smoothstep(-0.35, 0.55, depth);

    // Dual-lobe Fresnel angle: brightest facing lightDir, secondary glint on opposite corner.
    vec2 n = normalize(p + vec2(0.0001));
    vec2 lightDir = vec2(cos(lightAngle), sin(lightAngle));
    float cosA = dot(n, lightDir);
    float primaryArc = pow(clamp(cosA * 0.5 + 0.5, 0.0, 1.0), 2.2);
    float oppositeArc = pow(clamp(-cosA * 0.5 + 0.5, 0.0, 1.0), 3.0) * 0.42;
    float angular = 0.10 + primaryArc * 0.90 + oppositeArc;

    // Razor-thin 1.1px rim (peaks right at depth = 0.55px, gone by 1.35px).
    float rimLine = 1.0 - smoothstep(0.0, 0.85, abs(depth - 0.55));

    // Tight inner specular sheen hugging just the lit corner (fades within 10px, never a haze).
    float innerSheen = smoothstep(0.60, 1.0, cosA)
                     * (1.0 - smoothstep(0.5, 10.0, depth))
                     * 0.055;

    float edgeHl = rimLine * angular * 0.34 * rimStrength * sheenStrength;
    float hl = (edgeHl + innerSheen * sheenStrength) * max(boost, 0.0);
    hl = min(hl, 0.36) * inside;

    float a = clamp(hl * ink.a, 0.0, 1.0);
    fragColor = vec4(ink.rgb * a, a) * qt_Opacity;
}
