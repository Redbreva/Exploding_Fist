/// Runtime Metal shader source for crisp nearest-neighbor 8-bit display & BBC function-key strip.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

fragment float4 classicBlitFragment(FSOut in [[stage_in]],
                                    texture2d<float> classicTex [[texture(0)]],
                                    sampler nearestSampler [[sampler(0)]]) {
    float4 c = classicTex.sample(nearestSampler, in.uv);
    // Slight CRT scanline micro-contrast while keeping hard nearest-neighbor pixel edges
    float scan = 0.94 + 0.06 * sin(in.uv.y * 200.0 * 3.14159265 * 2.0);
    return float4(c.rgb * scan, 1.0);
}

struct SpriteInst {
    float4 posSize;
    float4 uv;
    float4 color;
    float4 extra;
};

struct SpriteU {
    float4 xform;
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          constant SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    const float2 q[6] = {
        float2(-0.5, -0.5), float2(0.5, -0.5), float2(-0.5, 0.5),
        float2(0.5, -0.5),  float2(0.5, 0.5),  float2(-0.5, 0.5)
    };
    const float2 tq[6] = {
        float2(0, 1), float2(1, 1), float2(0, 0),
        float2(1, 1), float2(1, 0), float2(0, 0)
    };
    SpriteInst s = inst[iid];
    float a = s.extra.x;
    float ca = cos(a), sa = sin(a);
    float2 p = q[vid] * s.posSize.zw;
    float2 r = float2(p.x * ca - p.y * sa, p.x * sa + p.y * ca) + s.posSize.xy;
    SVOut o;
    o.position = float4((r - u.xform.xy) * u.xform.zw, 0.0, 1.0);
    o.uv = mix(s.uv.xy, s.uv.zw, tq[vid]);
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]],
                               texture2d<float> atlas [[texture(0)]],
                               sampler s [[sampler(0)]]) {
    return atlas.sample(s, in.uv) * in.color;
}
"""#
