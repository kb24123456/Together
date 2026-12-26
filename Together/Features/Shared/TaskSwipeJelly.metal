#include <metal_stdlib>
using namespace metal;

// Follow and urgency taps. The padded 44pt tile stays centered through the handoff.
[[ stitchable ]] float2 taskSwipeJelly(float2 position, float elapsed, float direction) {
    float2 p = position - 22.0;
    float press = sin(3.14159265 * smoothstep(0.0, 0.155, elapsed));
    float lift = sin(3.14159265 * smoothstep(0.08, 0.25, elapsed));
    float speed = sin(3.14159265 * smoothstep(0.12, 0.52, elapsed));
    float land = sin(3.14159265 * smoothstep(0.43, 0.62, elapsed));
    // Reciprocal scales keep the sphere's apparent area stable.
    float stretch = 1.0 + 0.12 * press - 0.095 * lift + 0.14 * speed - 0.10 * land;
    float2 q = p * float2(1.0 / stretch, stretch);
    q.x += direction * (1.0 - saturate(p.y * p.y / 196.0)) * (0.85 * speed - 0.6 * land);
    return position + clamp(q - p, -5.0, 5.0);
}

// The title keeps its final layout throughout. Grow from a soft squash,
// stretch upward, then release with two successively smaller rebounds.
[[ stitchable ]] float2 taskFollowArrival(float2 position, float t) {
    if (t >= 1.0) return position;
    float2 p = position - 22.0;
    float rise = smoothstep(0.0, 0.34, t);
    float crest = sin(M_PI_F * smoothstep(0.11, 0.53, t));
    float settle = sin(M_PI_F * smoothstep(0.36, 0.75, t));
    float last = sin(M_PI_F * smoothstep(0.61, 1.0, t));
    float scale = mix(0.45, 1.0, rise) + 0.085 * crest - 0.03 * settle;
    float stretch = 1.0 - 0.19 * (1.0 - rise) + 0.115 * crest - 0.085 * settle + 0.032 * last;
    p.y -= 3.0 * (1.0 - rise) - 1.2 * crest + 0.6 * settle;
    float2 source = 22.0 + p * float2(stretch, 1.0 / stretch) / scale;
    return position + clamp(source - position, -12.0, 12.0);
}

// Compress, then spring upward. The composited tile shrinks uniformly
// after the crest so the final dot never needs extreme texture offsets.
[[ stitchable ]] float2 taskFollowDeparture(float2 position, float squash, float lift) {
    float stretch = 1.0 - 0.15 * squash + 0.11 * lift;
    float2 p = position - 22.0;
    p.y -= 1.3 * squash - 1.1 * lift;
    return 22.0 + p * float2(stretch, 1.0 / stretch);
}
