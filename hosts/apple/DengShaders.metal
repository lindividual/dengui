#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 liquidAurora(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float intensity
) {
    float2 safeSize = max(size, float2(1.0, 1.0));
    float2 uv = position / safeSize;
    float t = time * 0.85;
    float wave1 = sin(uv.x * 4.5 + t) * cos(uv.y * 3.2 - t * 0.7);
    float wave2 = sin((uv.x + uv.y) * 5.0 - t * 1.15);
    float blend = clamp(0.5 + 0.5 * (wave1 * 0.6 + wave2 * 0.4), 0.0, 1.0);

    half3 cA = half3(0.11h, 0.44h, 0.96h);
    half3 cB = half3(0.52h, 0.28h, 0.94h);
    half3 cC = half3(0.08h, 0.78h, 0.68h);
    half3 aurora = mix(mix(cA, cB, half(blend)), cC, half(0.35 + 0.35 * sin(uv.y * 3.14159 + t * 0.6)));

    half mixAmt = half(clamp(intensity, 0.0, 1.0) * 0.42);
    half3 outRgb = mix(color.rgb, aurora * color.a + color.rgb * (1.0h - color.a), mixAmt);
    return half4(outRgb, color.a);
}

[[ stitchable ]] half4 prismGrid(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float intensity
) {
    float2 safeSize = max(size, float2(1.0, 1.0));
    float2 uv = position / safeSize;
    float2 grid = abs(fract(uv * 10.0 - 0.5) - 0.5) / 0.06;
    float lineMask = 1.0 - clamp(min(grid.x, grid.y), 0.0, 1.0);
    float shimmer = 0.5 + 0.5 * sin((uv.x * 6.0 - uv.y * 4.0) + time * 1.4);

    half3 prism = half3(
        half(0.45 + 0.45 * sin(time + uv.x * 5.0)),
        half(0.45 + 0.45 * sin(time + uv.y * 5.0 + 2.094)),
        half(0.55 + 0.40 * sin(time + (uv.x + uv.y) * 4.0 + 4.188))
    );

    half amt = half(clamp(intensity, 0.0, 1.0) * (0.18 + 0.35 * lineMask * shimmer));
    half3 outRgb = mix(color.rgb, prism * color.a, amt);
    return half4(outRgb, color.a);
}
