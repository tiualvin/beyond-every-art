#include <metal_stdlib>
using namespace metal;

struct ScreenVertex {
    float4 position [[position]];
    float2 uv;
};

// Mirrored by five aligned SIMD4<Float>s in MetalPresenter.swift.
struct Scene {
    float4 viewport; // view width, height and paper center in points
    float4 pose;     // cos, sin, scale, starter visible
    float4 desk;     // RGB, display pixels per point
    float4 clip;     // fixed painting workspace in view points
    float4 sheet;    // paper width, height, artwork texels per point, corner radius
};

vertex ScreenVertex paperVertex(uint id [[vertex_id]]) {
    float2 uv = float2((id << 1u) & 2u, id & 2u);
    return { float4(uv.x * 2.f - 1.f, 1.f - uv.y * 2.f, 0.f, 1.f), uv };
}

inline float distanceToPaper(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.f)) + min(max(q.x, q.y), 0.f) - radius;
}

inline float3 pigment(float2 uv, texture2d<float> art, texture2d<float> paint, float starter) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    const float3 paper = float3(253.f, 249.f, 240.f) / 255.f;
    const float3 ink = float3(51.f, 26.f, 23.f) / 255.f;
    float4 source = art.sample(linearSampler, uv);
    float4 color = paint.sample(linearSampler, uv);
    float3 base = mix(paper, source.rgb, starter);
    float3 lower = color.rgb + (1.f - color.a) * base;
    // Immutable printed contours are never part of an undo or an erase.
    return mix(lower, min(ink, lower), source.a);
}

fragment float4 paperFragment(ScreenVertex in [[stage_in]],
                              constant Scene &scene [[buffer(0)]],
                              texture2d<float> art [[texture(0)]],
                              texture2d<float> paint [[texture(1)]]) {
    float2 screen = in.uv * scene.viewport.xy;
    if (any(screen < scene.clip.xy) || any(screen >= scene.clip.zw)) return float4(scene.desk.rgb, 1.f);
    float2 canvas = screen - scene.viewport.zw;
    float2x2 inverseRotation = float2x2(float2(scene.pose.x, -scene.pose.y),
                                        float2(scene.pose.y, scene.pose.x));
    float2 local = inverseRotation * canvas / scene.pose.z;
    float2 halfSize = scene.sheet.xy * 0.5f;
    float distance = distanceToPaper(local, halfSize, scene.sheet.w) * scene.pose.z;
    float2 shifted = inverseRotation * (canvas - float2(0.f, 5.f)) / scene.pose.z;
    float shadow = distanceToPaper(shifted, halfSize, scene.sheet.w) * scene.pose.z;
    float3 desk = scene.desk.rgb * (1.f - 0.14f * (1.f - smoothstep(-5.f, 16.f, shadow)));
    float edge = 0.75f / scene.desk.w;
    if (distance > edge) return float4(desk, 1.f);

    float2 uv = local / scene.sheet.xy + 0.5f;
    float footprint = 1.f / (scene.pose.z * scene.desk.w);
    float3 image;
    // Shrink the sample pattern continuously to the center during a pinch.
    // At the single-sample boundary all four positions coincide.
    float offset = 0.25f * smoothstep(1.10f, 1.40f, footprint * scene.sheet.z);
    if (offset > 0.f) {
        float2 dx = inverseRotation[0] * offset * footprint / scene.sheet.xy;
        float2 dy = inverseRotation[1] * offset * footprint / scene.sheet.xy;
        image = 0.25f * (pigment(uv + dx + dy, art, paint, scene.pose.w)
                       + pigment(uv + dx - dy, art, paint, scene.pose.w)
                       + pigment(uv - dx + dy, art, paint, scene.pose.w)
                       + pigment(uv - dx - dy, art, paint, scene.pose.w));
    } else {
        image = pigment(uv, art, paint, scene.pose.w);
    }
    return float4(mix(image, desk, smoothstep(-edge, edge, distance)), 1.f);
}
