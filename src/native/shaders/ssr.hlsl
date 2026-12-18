// Screen-space reflections over the pre-tonemap HDR scene plane.
//
// Inputs come from two producers:
//  - scene.hlsl ps_refl_gbuf: a half-res reflection G-buffer re-rendered
//    from the frame's reflective draw items only (env families 5/6/13 +
//    water). RG = octahedral-encoded WORLD-space normal, B = linear view
//    depth, A = reflectivity weight, NEGATED for surfaces that never write
//    scene depth (water / blended fam-13 glass); those use an in-front
//    visibility rule instead of the exact depth match.
//  - a full-res linear view-Z plane (the SSAO linearize output when AO ran
//    this frame, else ps_linearize below).
//
// Pass chain (own binding layout: b0 root constants + t0/t1/t2 single-
// texture tables + point/linear clamp samplers):
//   ps_linearize  scene depth -> view Z, R32_FLOAT full res (only when the
//                 SSAO pass did not already produce the plane this frame)
//   ps_march      half res: reconstruct the view-space ray, reflect about
//                 the G-buffer normal, march the full-res depth plane and
//                 sample the HDR scene at the hit. rgb = reflected color,
//                 a = ray confidence (facing / edge / precision fades).
//   ps_composite  full res onto the HDR scene plane (src-alpha blend):
//                 a = confidence x reflectivity x intensity. The material's
//                 static cube-reflection term stays in the scene as the
//                 fallback; SSR blends over it where a ray hit.
//
// Spaces: the march runs in the SSAO passes' "AO view space", positions
// from ViewPos(uv, z) built with |m00|/|m11|, i.e. the real view space with
// each axis mirrored by its projection sign (the guest projection has
// NEGATIVE m00). Reflection directions are mirror-SENSITIVE, so vrow0..2
// fold the same axis signs into the world->view normal rotation; ray
// geometry and screen projection then stay consistent by construction.
cbuffer C : register(b0) {
  float4 size;   // xy = dest size in px, zw = 1 / size
  float4 proj;   // x = |m00|, y = |m11|, z = m22, w = m32 (row-vector proj)
  float4 vrow0;  // world->AO-view rotation rows: n_view = n.x * vrow0.xyz
  float4 vrow1;  //   + n.y * vrow1.xyz + n.z * vrow2.xyz
  float4 vrow2;
  float4 p0;     // x = march steps, y = thickness (view units),
                 // z = composite intensity, w = debug mode
  float4 p1;     // x = max ray distance, yz = inverse full-res size
  float4 p2;     // graphics build-up showcase: x = split position in output
                 // pixels, y/z = SSR visibility (0/1) left/right of the
                 // split (both 1 when the showcase is off), w = path mode
};
// Per-pass t0/t1/t2 roles (each entry uses one of the overlapping
// declarations; the rest drop out at compile):
//   ps_linearize  t0 = scene depth (2D or 2DMS under SSR_MSAA)
//   ps_march      t0 = G-buffer, t1 = linear depth, t2 = HDR scene
//   ps_composite  t0 = SSR result, t1 = G-buffer, t2 = linear depth
#ifdef SSR_MSAA
Texture2DMS<float> depth_ms : register(t0);
#endif
Texture2D<float> tex0d : register(t0);
Texture2D<float4> tex0 : register(t0);
Texture2D<float> tex1 : register(t1);
Texture2D<float4> tex1c : register(t1);
Texture2D<float4> tex2 : register(t2);
Texture2D<float> tex2d : register(t2);
SamplerState smp_point : register(s0);
SamplerState smp_linear : register(s1);

struct VSOut {
  float4 pos : SV_Position;
  float2 uv : TEXCOORD0;
};
VSOut vs_main(uint id : SV_VertexID) {
  VSOut o;
  float2 uv = float2((id << 1) & 2, id & 2);
  o.pos = float4(uv * float2(2, -2) + float2(-1, 1), 0, 1);
  o.uv = uv;
  return o;
}

// Device depth -> view-space Z. Row-vector projection with m23 = 1:
// ndc_z = m22 + m32 / z_view. Handles both reversed-Z (m32 > 0) and
// forward-Z (m32 < 0).
float LinearZ(float d) {
  float denom = proj.w < 0.0f ? min(d - proj.z, -1e-6f) : max(d - proj.z, 1e-6f);
  return clamp(proj.w / denom, 0.05f, 4e5f);
}

float ps_linearize(VSOut i) : SV_Target {
#ifdef SSR_MSAA
  float d = depth_ms.Load(int2(i.pos.xy), 0);
#else
  float d = tex0d.Load(int3(int2(i.pos.xy), 0));
#endif
  return LinearZ(d);
}

// AO-view-space position from UV + linear Z (the |m00|/|m11| mirrored view
// space every SSR quantity lives in; see the header note).
float3 ViewPos(float2 uv, float z) {
  float2 ndc = float2(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f);
  return float3(ndc.x * z / proj.x, ndc.y * z / proj.y, z);
}

// AO-view-space position -> screen UV (the exact ViewPos inverse).
float2 ViewUv(float3 q) {
  float2 ndc = float2(q.x * proj.x / q.z, q.y * proj.y / q.z);
  return float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
}

#include "ray_query_screen.hlsli"

// Octahedral normal decode (ps_refl_gbuf encodes; unit vectors only).
float3 OctDecode(float2 e) {
  float3 n = float3(e.x, e.y, 1.0f - abs(e.x) - abs(e.y));
  if (n.z < 0.0f) {
    n.xy = float2((1.0f - abs(e.y)) * (e.x >= 0.0f ? 1.0f : -1.0f),
                  (1.0f - abs(e.x)) * (e.y >= 0.0f ? 1.0f : -1.0f));
  }
  return normalize(n);
}

// G-buffer visibility vs the scene depth: opaque reflective surfaces
// (signed_w > 0) wrote the depth buffer, so their stored depth must MATCH
// it; a mismatch means another surface occludes this G-buffer texel.
// Water / blended glass (signed_w < 0) never write depth; they are visible
// exactly when they sit IN FRONT of the opaque depth.
// grazing = 1 - |N.V|: on surfaces seen edge-on the view depth changes by
// meters across one half-res G-buffer texel, so the match window must widen
// with slope; a fixed window rejects valid texels in a dither pattern
// (stippled reflection dropout concentrated on grazing panes).
float GbufVisible(float gz, float sz, float signed_w, float grazing) {
  float eps = max(gz * 0.04f, 0.3f) * (1.0f + 8.0f * grazing * grazing);
  if (signed_w < 0.0f) {
    return gz < sz + eps ? 1.0f : 0.0f;
  }
  return abs(gz - sz) < eps ? 1.0f : 0.0f;
}

float PathHash(float2 p) {
  p = frac(p * float2(123.34f, 456.21f));
  p += dot(p, p + 45.32f);
  return frac(p.x * p.y);
}

// Sample a narrow cone around a mirror direction. A stable per-pixel seed
// avoids frame-to-frame shimmer without requiring a temporal history buffer.
float3 PathSampleCone(float3 axis, float roughness, float2 seed) {
  axis = normalize(axis);
  float u = PathHash(seed);
  float v = PathHash(seed + float2(17.0f, 59.0f));
  float cos_theta = lerp(1.0f, cos(roughness), u);
  float sin_theta = sqrt(max(0.0f, 1.0f - cos_theta * cos_theta));
  float phi = 6.28318530718f * v;
  float3 helper = abs(axis.z) < 0.9f ? float3(0.0f, 0.0f, 1.0f)
                                    : float3(0.0f, 1.0f, 0.0f);
  float3 tangent = normalize(cross(helper, axis));
  float3 bitangent = cross(axis, tangent);
  return normalize(axis * cos_theta +
                   sin_theta * (tangent * cos(phi) + bitangent * sin(phi)));
}

// Experimental screen-space specular path tracing for captured glass and
// water. The depth plane is the only geometry structure, so paths see visible
// on-screen surfaces only. Depth-derived normals continue up to three bounces;
// pre-tonemap HDR scene samples supply radiance at each hit. The material's
// cube reflection remains the miss/off-screen fallback in the composite.
float4 TraceScreenPath(float3 origin, float3 direction, float2 seed) {
  float3 radiance = 0.0f;
  float throughput = 1.0f;
  float confidence = 0.0f;
  float weight_sum = 0.0f;
  [loop] for (int bounce = 0; bounce < 3; ++bounce) {
    SkateScreenRay ray;
    ray.origin_view = origin;
    ray.direction_view = direction;
    ray.max_distance = p1.x;
    ray.thickness = p0.y;
    ray.steps = clamp(p0.x, 12.0f, 32.0f);
    ray.jitter = PathHash(seed + float2(float(bounce) * 13.0f, 7.0f));
    SkateScreenRayHit hit = SkateTraceScreenRay(ray, proj);
    if (hit.status != SKATE_RAY_QUERY_HIT) {
      break;
    }

    float2 edge_distance = min(hit.uv, 1.0f - hit.uv);
    float edge = saturate(min(edge_distance.x, edge_distance.y) * 12.0f);
    float sample_weight = throughput * 0.55f;
    float3 hit_color = min(tex2.SampleLevel(smp_linear, hit.uv, 0).rgb, 3.0f);
    radiance += hit_color * sample_weight;
    confidence += edge * sample_weight;
    weight_sum += sample_weight;

    if (bounce == 2 || edge < 0.05f) {
      break;
    }

    float hit_depth = tex1.SampleLevel(smp_point, hit.uv, 0);
    float3 hit_position = ViewPos(hit.uv, hit_depth);
    float2 right_uv = hit.uv + float2(p1.y, 0.0f);
    float2 down_uv = hit.uv + float2(0.0f, p1.z);
    float3 right_position = ViewPos(right_uv, tex1.SampleLevel(smp_point, right_uv, 0));
    float3 down_position = ViewPos(down_uv, tex1.SampleLevel(smp_point, down_uv, 0));
    float3 normal_unorm = cross(right_position - hit_position,
                                down_position - hit_position);
    float3 hit_normal = dot(normal_unorm, normal_unorm) < 1e-6f
                            ? -direction
                            : normalize(normal_unorm);
    if (dot(hit_normal, direction) > 0.0f) {
      hit_normal = -hit_normal;
    }
    direction = PathSampleCone(reflect(direction, hit_normal), 0.18f,
                               seed + float2(float(bounce) * 31.0f, 23.0f));
    origin = hit_position + hit_normal * max(0.02f, hit_depth * 0.003f);
    throughput *= 0.55f;
  }

  if (weight_sum <= 1e-4f) {
    return float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  return float4(radiance / weight_sum, saturate(confidence / weight_sum));
}

float4 ps_march(VSOut i) : SV_Target {
  // Debug 4 (ray autopsy): color-code where each ray terminates;
  // green = G-buffer visibility rejected, blue = degenerate direction,
  // magenta = crossed the near plane, cyan = left the screen,
  // yellow = ran out of steps with no crossing, red = crossing found but
  // thicker than the window every time, white x conf = accepted hit.
  const bool autopsy = p0.w > 3.5f;
  float4 g = tex0.SampleLevel(smp_point, i.uv, 0);
  float wrefl = abs(g.a);
  float gz = g.b;
  if (wrefl < 0.004f) {
    return float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  float3 P = ViewPos(i.uv, gz);
  float3 nw = OctDecode(g.rg);
  float3 N = normalize(nw.x * vrow0.xyz + nw.y * vrow1.xyz +
                       nw.z * vrow2.xyz);
  float3 V = normalize(P);
  float grazing = 1.0f - saturate(abs(dot(N, V)));
  float sz = tex1.SampleLevel(smp_point, i.uv, 0);
  if (GbufVisible(gz, sz, g.a, grazing) < 0.5f) {
    return autopsy ? float4(0.0f, 1.0f, 0.0f, 1.0f)
                   : float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  float3 R = reflect(V, N);
  // Toward-camera rays are allowed: a mirror facing the viewer bounces
  // exactly that way, and the march still resolves hits against the depth
  // buffer; the reflected subject is painted from its camera-facing
  // texels (the standard screen-space approximation; this is what puts the
  // skater in the glass). Only rays aimed at the camera POSITION itself
  // are degenerate (they reflect the viewpoint, which has no on-screen
  // content); fade those out instead of popping.
  // Keep this gate TIGHT: the self-reflection zone (skater in the glass)
  // has ray directions within ~25 degrees of the to-camera axis, and a wide
  // fade here erases it wholesale (the autopsy's blue disc). Only rays
  // within a few degrees of the camera point itself are unresolvable.
  float degen = 1.0f - smoothstep(0.95f, 0.995f, dot(R, -V));
  if (degen <= 0.0f) {
    return autopsy ? float4(0.0f, 0.0f, 1.0f, 1.0f)
                   : float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  // Lift the origin off the surface (depth-proportional) so grazing rays
  // don't re-hit their own G-buffer texel as instant self-intersections.
  P += N * (0.02f + gz * 0.004f);

  if (p2.w > 0.5f) {
    float2 seed = floor(i.pos.xy);
    float3 path_direction = PathSampleCone(R, 0.12f, seed);
    return TraceScreenPath(P, path_direction, seed);
  }

  // Small phase jitter; the composite's confidence-weighted blur and the
  // bilinear upsample integrate it. Kept small to avoid diagonal smearing.
  float jitter = 0.5f * frac(52.9829189f *
                             frac(dot(i.pos.xy,
                                      float2(0.06711056f, 0.00583715f))));
  SkateScreenRay ray;
  ray.origin_view = P;
  ray.direction_view = R;
  ray.max_distance = p1.x;
  ray.thickness = p0.y;
  ray.steps = p0.x;
  ray.jitter = jitter;
  SkateScreenRayHit hit = SkateTraceScreenRay(ray, proj);
  if (hit.status == SKATE_RAY_QUERY_SCREEN_EXIT) {
    return autopsy ? float4(0.0f, 1.0f, 1.0f, 1.0f)
                   : float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  if (hit.status != SKATE_RAY_QUERY_HIT) {
    float3 death = hit.status == SKATE_RAY_QUERY_THICKNESS_REJECT
                       ? float3(1.0f, 0.0f, 0.0f)
                       : float3(1.0f, 1.0f, 0.0f);
    return autopsy ? float4(death, 1.0f) : float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
  float2 hit_uv = hit.uv;
  // Confidence: the tight degenerate fade and a screen-edge fade at the hit
  // (content leaving the screen hands off to the cube term smoothly). The
  // DDA needs no distance or precision shaping; a hit is a hit.
  float2 eb = min(hit_uv, 1.0f - hit_uv);
  float edge = saturate(min(eb.x, eb.y) * 12.0f);
  float conf = degen * edge;
  if (autopsy) {
    return float4(conf, conf, conf, 1.0f);  // accepted hit: white x conf
  }
  // Firefly clamp: the scene plane is pre-tonemap HDR; reflected sun-lit
  // texels above the tone curve's range sparkle hard at half res.
  float3 col = min(tex2.SampleLevel(smp_linear, hit_uv, 0).rgb, 3.0f);
  return float4(col, conf);
}

float4 ps_composite(VSOut i) : SV_Target {
#ifndef SHOWCASE
#define SHOWCASE 0
#endif
#if SHOWCASE
  // Showcase gate: alpha 0 leaves the scene plane untouched on a side
  // whose build-up stage has not revealed reflections yet. Compiled in
  // only for the SHOWCASE=1 variant swapped in during a run.
  if ((i.pos.x < p2.x ? p2.y : p2.z) < 0.5f) {
    return float4(0.0f, 0.0f, 0.0f, 0.0f);
  }
#endif
  float4 g = tex1c.SampleLevel(smp_point, i.uv, 0);
  float wrefl = abs(g.a);
  float dbg = p0.w;
  if (dbg > 1.5f && dbg < 2.5f) {
    // Debug 2: G-buffer world normals (black where no reflective surface).
    float3 nw = wrefl < 0.004f ? float3(-1.0f, -1.0f, -1.0f) : OctDecode(g.rg);
    return float4(nw * 0.5f + 0.5f, 1.0f);
  }
  if (dbg > 3.5f) {
    // Debug 4: the march's ray-autopsy plane, raw.
    return float4(tex0.SampleLevel(smp_point, i.uv, 0).rgb, 1.0f);
  }
  float sz = tex2d.SampleLevel(smp_point, i.uv, 0);
  float vis = 0.0f;
  if (wrefl >= 0.004f) {
    float3 n = normalize(OctDecode(g.rg).x * vrow0.xyz +
                         OctDecode(g.rg).y * vrow1.xyz +
                         OctDecode(g.rg).z * vrow2.xyz);
    float3 v = normalize(ViewPos(i.uv, g.b));
    vis = GbufVisible(g.b, sz, g.a, 1.0f - saturate(abs(dot(n, v))));
  }
  if (dbg > 2.5f) {
    // Debug 3: reflectivity (red) x depth visibility (green).
    return float4(wrefl, vis, 0.0f, 1.0f);
  }
  // Confidence-weighted 5-tap cross over the half-res SSR plane: the
  // jittered march resolves per-pixel hit phase noise (reflected thin
  // geometry over bright content sparkles otherwise); weighting by
  // confidence keeps misses from bleeding black into hits.
  float2 hs = size.zw;  // one texel of the half-res SSR plane
  float4 s0 = tex0.SampleLevel(smp_linear, i.uv, 0);
  float4 s1 = tex0.SampleLevel(smp_linear, i.uv + float2(hs.x, 0.0f), 0);
  float4 s2 = tex0.SampleLevel(smp_linear, i.uv - float2(hs.x, 0.0f), 0);
  float4 s3 = tex0.SampleLevel(smp_linear, i.uv + float2(0.0f, hs.y), 0);
  float4 s4 = tex0.SampleLevel(smp_linear, i.uv - float2(0.0f, hs.y), 0);
  float wsum = s0.a * 6.0f + s1.a + s2.a + s3.a + s4.a;
  float4 ssr;
  ssr.rgb = wsum > 1e-4f
                ? (s0.rgb * s0.a * 6.0f + s1.rgb * s1.a + s2.rgb * s2.a +
                   s3.rgb * s3.a + s4.rgb * s4.a) / wsum
                : s0.rgb;
  ssr.a = wsum * (1.0f / 10.0f);
  if (dbg > 0.5f) {
    // Debug 1: raw SSR color, confidence as a blue lift where colorless.
    return float4(ssr.rgb + float3(0.0f, 0.0f, 0.15f * ssr.a), 1.0f);
  }
  return float4(ssr.rgb, saturate(ssr.a * wrefl * vis * p0.z));
}
