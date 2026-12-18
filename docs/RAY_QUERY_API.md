# Screen-space ray query API

The native renderer has an HLSL ray-query API in `src/native/shaders/ray_query_screen.hlsli`. The D3D12 SSR and screen-space path-tracing modes call it. Vulkan's checked-in SPIR-V is regenerated from the same `ssr.hlsl` source with `tools/generate_ssr_spirv.py`.

## Interface

`SkateScreenRay` contains a view-space origin and direction, maximum distance, depth thickness, step count, and per-ray jitter. `SkateTraceScreenRay(ray, projection)` returns a `SkateScreenRayHit` containing the sampled UV, distance along the ray, view depth, depth separation, and a status:

- `SKATE_RAY_QUERY_HIT`: a depth-buffer intersection passed the thickness test.
- `SKATE_RAY_QUERY_MISS`: no intersection was found within the sampled steps.
- `SKATE_RAY_QUERY_SCREEN_EXIT`: the projected ray had no usable segment inside the viewport.
- `SKATE_RAY_QUERY_THICKNESS_REJECT`: the ray crossed scene depth but no crossing passed the thickness test.

The query projects the ray to screen space, samples the current linear-depth texture, and refines a crossing with six bisection steps. SSR samples the HDR scene at a hit and fades at screen edges. The optional path mode chains up to three queries, estimates secondary hit normals from depth, and samples the same HDR plane for bounce radiance.

## Limits

This is a depth-buffer ray query. It sees only the current camera's visible depth, so it cannot hit off-screen geometry, objects hidden behind the nearest surface, or unrendered geometry. The path mode is limited to selected glass and water surfaces and is not full-scene path tracing or global illumination. Neither mode is DXR or Vulkan ray-tracing-pipeline support; the renderer does not build hardware acceleration structures or use RT cores. Full-scene hardware tracing still needs backend and streamed-geometry support that this branch's shared RHI does not expose.

Regenerate the Vulkan SSR blobs with DXC 1.9.2602.17 (the version recorded by the other native shader-generation tools): `python tools/generate_ssr_spirv.py --dxc <path-to-dxc>`. Add `--check` to compare without writing.
