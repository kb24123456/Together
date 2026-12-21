#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace HomeCompletion {
    // Half-standard-deviation steps. The center of the clear glyph uses one sample.
    float ink(SwiftUI::Layer layer, float2 center, float sigma) {
        if (sigma < 0.058) return layer.sample(center).a;
        constexpr float weights[] = { 1.0, 0.882497, 0.606531, 0.324652, 0.135335 };
        float sum = 0.0;
        for (int j = -4; j <= 4; ++j) {
            for (int i = -4; i <= 4; ++i) {
                float2 sample = center + float2(i, j) * (sigma * 0.5);
                sum += weights[abs(i)] * weights[abs(j)] * layer.sample(sample).a;
            }
        }
        return sum / (4.89803 * 4.89803);
    }
}

[[ stitchable ]] half4 completionLift(
    float2 position, SwiftUI::Layer layer, float2 origin, float t, half4 coral
) {
    float2 p = position - origin;
    if (t <= 0.0 || t >= 0.96 || p.y > -8.0 || p.y < -50.0) return half4(0);

    float emerge = 1.0 - pow(1.0 - saturate(t / 0.255), 2.31);
    float coast = 1.0 - pow(1.0 - saturate(t / 0.96), 1.48);
    float2 center = float2(6.5 * coast, -8.0 - 15.8 * emerge - 13.4 * coast);
    float scale = 0.66 + 0.34 * emerge
        + 0.095 * smoothstep(0.01, 0.17, t) * (1.0 - smoothstep(0.17, 0.346, t));
    float2 q = (p - center) / scale;
    float life = smoothstep(0.009, 0.109, t) * (1.0 - smoothstep(0.498, 0.936, t));
    life *= smoothstep(-45.6, -37.6, p.y) * (1.0 - smoothstep(-17.0, -11.0, p.y));

    half4 color = half4(0);
    if (life > 0.0 && abs(q.x) < 32.0 && abs(q.y) < 18.0) {
        // Defocus travels from the top of the glyph to its baseline before it fades.
        float depth = smoothstep(-8.0, 8.0, q.y);
        float blur = smoothstep(0.332, 0.832, t + 0.096 * (0.5 - depth));
        float sigma = 0.55 * (1.0 - smoothstep(0.028, 0.149, t)) + 3.9 * blur;
        color = coral * half(life * HomeCompletion::ink(layer, origin + q, sigma));
    }
    for (int i = 0; i < 3; ++i) {
        float k = saturate((t - 0.056 - 0.037 * i) / 0.37);
        if (k <= 0.0 || k >= 1.0) continue;
        float2 a = i == 0 ? float2(-0.99, 0.11) : i == 1 ? float2(-0.82, -0.61) : float2(-0.49, -0.87);
        float2 tip = center + a * (10.0 + (1.0 - pow(1.0 - k, 2.1)) * (i == 2 ? 5.6 : 9.3));
        float visibility = smoothstep(0.0, 0.25, k) * (1.0 - smoothstep(0.36, 1.0, k));
        float2 v = tip - p;
        float d = length(v - a * clamp(dot(v, a), 0.0, (i == 1 ? 2.7 : 1.7) * visibility));
        half4 tint = mix(coral, half4(1.0, 0.68, 0.28, 1.0), half(0.18 + 0.22 * i));
        color = mix(color, tint, half((1.0 - smoothstep(-0.22, 0.22, d - 0.86 * visibility)) * visibility));
    }
    return color;
}
