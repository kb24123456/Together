#include <metal_stdlib>
#include <SwiftUI/SwiftUI.h>
using namespace metal;

// Signed distance to the rounded card, in the same points as the list viewport.
static float peekDistance(float2 point, float4 card, float corner) {
    float2 d = abs(point - card.xy) - card.zw + corner;
    return length(max(d, 0.0f)) + min(max(d.x, d.y), 0.0f) - corner;
}

[[ stitchable ]] half4 screenshotPeekBlur(
    float2 position, SwiftUI::Layer layer, float2 viewport, float4 card,
    float corner, float strength, float density, float horizontal
) {
    float2 point = position * density;
    float distance = peekDistance(point, card, corner);
    float radius = 28.0f * strength * (1.0f - smoothstep(0.0f, 160.0f, distance));
    bool first = horizontal > 0.5f;
    if (radius < 0.01f) {
        return first ? layer.sample(position) : half4(0);
    }

    // Separable Gaussian. At maximum radius each bilinear tap covers a pair of texels.
    float2 axis = first ? float2(1, 0) : float2(0, 1);
    float4 sum = float4(layer.sample(position));
    float total = 1.0f;
    for (int i = 1; i <= 14; ++i) {
        float u = (2.0f * float(i) - 0.5f) / 28.0f;
        float weight = 2.0f * exp(-4.5f * u * u);
        float2 delta = axis * (radius * u);
        float2 a = clamp(point - delta, float2(0.5f), viewport - 0.5f);
        float2 b = clamp(point + delta, float2(0.5f), viewport - 0.5f);
        sum += weight * float4(layer.sample(a / density) + layer.sample(b / density));
        total += 2.0f * weight;
    }
    // Fade out only at subpixel radii to avoid exposing the reduced-resolution source.
    float coverage = first ? 1.0f : smoothstep(0.0f, 2.0f, radius);
    return half4(sum * (coverage / total));
}
