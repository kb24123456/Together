#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 appearanceReveal(
    float2 position, SwiftUI::Layer layer, float2 size, float2 origin, float progress
) {
    float t = saturate(progress);
    float2 delta = position - origin;
    float distance = length(delta);
    float reach = length(max(origin, size - origin));

    // Accelerate out of the pinhole, then spread a broad penumbra past the last corner.
    float radius = 1.54 * t * smoothstep(-0.04, 0.40, t);
    float feather = min(0.52, 0.02 + 0.92 * radius);
    float light = 1.0 - smoothstep(radius - feather, radius + feather, distance / reach);
    light *= smoothstep(0.0, 0.10, t);

    // A single damped radial wave briefly bends the rows as the light passes.
    float wave = distance - t * reach * 1.12;
    float displacement = 12.0 * sin(wave * 0.033) * exp(-wave * wave * 0.00010)
        * smoothstep(0.0, 72.0, distance) * (1.0 - smoothstep(0.25, 0.78, t));
    float2 samplePoint = position + delta / max(distance, 1.0) * displacement;
    half4 pixel = layer.sample(clamp(samplePoint, float2(0.0), size));
    return half4(pixel.rgb * half(light), 1.0h);
}
