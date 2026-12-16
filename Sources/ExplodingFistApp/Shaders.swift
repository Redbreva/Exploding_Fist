/// Runtime Metal shader source for crisp 1985 ZX Spectrum ULA display, Hi-Res Remaster,
/// procedural particles/shadows, and BBC function-key strip.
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
    return float4(c.rgb, 1.0);
}

// MARK: - Hi-Res Backdrop Uniforms & Fragment

struct HiResBackdropU {
    float time;
    float fxEnabled;
    int stageKind; // 0 = Buddha, 1 = Fuji/Pond, 2 = Dojo, 3 = Title
    float shakeX;
    float shakeY;
    float3 pad;
};

fragment float4 hiresBackdropFragment(FSOut in [[stage_in]],
                                      texture2d<float> bgTex [[texture(0)]],
                                      sampler linearSampler [[sampler(0)]],
                                      constant HiResBackdropU& u [[buffer(0)]]) {
    float2 uv = in.uv + float2(u.shakeX / 1024.0, u.shakeY / 768.0);
    // Gentle water-band horizontal ripple on Mt. Fuji koi pond (x: 0.51..0.90, y: 0.54..0.64)
    if (u.fxEnabled > 0.5 && u.stageKind == 1 &&
        uv.x > 0.50 && uv.x < 0.91 && uv.y > 0.54 && uv.y < 0.64) {
        float w = sin(uv.y * 190.0 - u.time * 2.4 + uv.x * 16.0) * 0.00085;
        uv.x += w;
    }
    uv = clamp(uv, float2(0.001), float2(0.999));
    float4 c = bgTex.sample(linearSampler, uv);

    if (u.fxEnabled > 0.5) {
        if (u.stageKind == 2) {
            // Dojo warm breathing paper lantern halo around (0.50, 0.345) + sunbeam warmth
            float2 dLantern = (uv - float2(0.50, 0.345)) * float2(1.0, 0.78);
            float rL = length(dLantern);
            float pulse = 0.85 + 0.15 * sin(u.time * 2.1);
            float lanternGlow = exp(-rL * rL * 72.0) * 0.16 * pulse;
            c.rgb += float3(1.0, 0.62, 0.18) * lanternGlow;

            // Diagonal sunlit dust beam from right sliding doorway
            float beamCoord = (uv.x - 0.86) * 0.95 + (uv.y - 0.36) * 0.55;
            float beam = smoothstep(-0.22, -0.02, beamCoord) * (1.0 - smoothstep(0.02, 0.24, beamCoord));
            float doorMask = smoothstep(0.45, 0.85, uv.x) * smoothstep(0.28, 0.42, uv.y) * (1.0 - smoothstep(0.75, 0.95, uv.y));
            c.rgb += float3(1.0, 0.88, 0.62) * beam * doorMask * 0.08;
        } else if (u.stageKind == 1) {
            // Subtle sunlit sparkle on koi pond surface
            float2 pPond = (uv - float2(0.70, 0.59)) * float2(2.6, 8.0);
            float shimmer = max(0.0, sin(uv.x * 95.0 + u.time * 1.9) * cos(uv.y * 140.0 - u.time * 1.4));
            float maskPond = smoothstep(1.0, 0.2, length(pPond));
            c.rgb += float3(0.95, 0.98, 1.0) * pow(shimmer, 6.0) * maskPond * 0.18;
        }
    }
    return float4(c.rgb, 1.0);
}

// MARK: - Hi-Res Quad Instance (Sprites, Shadows, FX)

struct SpriteInst {
    float4 posSize;
    float4 uv;
    float4 color;
    float4 extra; // x=rotation, y=kind (0=tex, 1=shadow, 2=sakura/dust, 3=shockwave)
};

struct SpriteU {
    float4 xform;
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float2 localUV;
    float4 color;
    float kind;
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
    o.localUV = q[vid] * 2.0; // -1..1
    o.color = s.color;
    o.kind = s.extra.y;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]],
                               texture2d<float> atlas [[texture(0)]],
                               sampler s [[sampler(0)]]) {
    if (in.kind > 0.5 && in.kind < 1.5) {
        // Soft colored-pencil directional contact shadow
        float r2 = dot(in.localUV, in.localUV);
        float a = exp(-r2 * 2.6) * smoothstep(1.0, 0.25, r2) * in.color.a;
        return float4(in.color.rgb * a, a);
    } else if (in.kind >= 1.5 && in.kind < 2.5) {
        // Sakura petal / warm sunlight dust mote
        float r = length(in.localUV);
        float a = smoothstep(1.0, 0.15, r) * in.color.a;
        return float4(in.color.rgb * a, a);
    } else if (in.kind >= 2.5) {
        // Expanding ink-brush / impact ring
        float r = length(in.localUV);
        float ring = exp(-pow((r - 0.72) * 5.5, 2.0)) * (1.0 - smoothstep(0.88, 1.0, r));
        float a = ring * in.color.a;
        return float4(in.color.rgb * a, a);
    }
    return atlas.sample(s, in.uv) * in.color;
}
"""#