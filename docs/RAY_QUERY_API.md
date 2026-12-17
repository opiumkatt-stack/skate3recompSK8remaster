# Screen-space ray query API

The native renderer now has an HLSL ray-query API in `src/native/shaders/ray_query_screen.hlsli`. The D3D12 SSR shader calls it. Vulkan uses checked-in SPIR-V generated from the previous inlined version of the same depth ray-march algorithm; its current blob does not contain the new named helper yet.

## Interface

`SkateScreenRay` contains a view-space origin and direction, maximum distance, depth thickness, step count, and per-ray jitter. `SkateTraceScreenRay(ray, projection)` returns a `SkateScreenRayHit` containing the sampled UV, distance along the ray, view depth, depth separation, and a status:

- `SKATE_RAY_QUERY_HIT`: a depth-buffer intersection passed the thickness test.
- `SKATE_RAY_QUERY_MISS`: no intersection was found within the sampled steps.
- `SKATE_RAY_QUERY_SCREEN_EXIT`: the projected ray had no usable segment inside the viewport.
- `SKATE_RAY_QUERY_THICKNESS_REJECT`: the ray crossed scene depth but no crossing passed the thickness test.

The query projects the ray to screen space, samples the current linear-depth texture, and refines a crossing with six bisection steps. Consumers provide their own material response after a hit; SSR samples the HDR scene at the returned UV and fades at screen edges.

## Limits

This is a depth-buffer ray query. It sees only the current camera's visible depth, so it cannot hit off-screen geometry, objects hidden behind the nearest surface, or unrendered geometry. It is not DXR or Vulkan ray-tracing-pipeline support, does not build acceleration structures, and does not provide path tracing or global illumination. Those features need backend and streamed-geometry support that this branch's RHI does not expose. Vulkan's SPIR-V blob still needs regeneration with the helper before future HLSL changes to this API can be relied on by Vulkan.
