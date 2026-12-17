# SK8 Remaster: graphics and water development plan

This document tracks the visual direction and implementation order for the SK8 Remaster fork. It is a development plan, not a claim that the planned effects are already implemented.

## Visual direction

Target a modern, high-fidelity presentation while retaining Skate 3's recognizable visual identity:

- Keep the game's original silhouettes, character proportions, animation feel, readable colors, graffiti, signage, and skate-video atmosphere.
- Improve material response, texture detail, geometric detail, lighting, shadows, reflections, atmospheric depth, and environmental effects.
- Prefer physically plausible materials and lighting over a generic photorealistic color grade.
- Preserve a scalable renderer path: quality settings must have meaningful performance costs and safe fallbacks.

## What the current fork already contains

Inspection of the current `main` branch found these foundations:

- Native Direct3D 12 and Vulkan renderer.
- Existing HDR scene path, bloom, sun shafts, haze, MSAA, extended draw distance, and GTAO/SSAO controls.
- Dedicated water material shader code in `src/native/shaders/scene_water.hlsli`.
- Existing water families for flowing water, ocean surfaces, and the ocean reflection horizon sheet.
- Animated dual normal-map sampling for flowing water and environment-cube reflection terms.
- An SSR pass in `src/native/shaders/ssr.hlsl` that can reflect on-screen scene content on reflective surfaces, including water.
- SSR is currently opt-in/disabled by default in `src/skate3_native_scene.cpp`; its own comment cites residual smearing/noise as the reason it is experimental.

These are useful foundations, but they do not prove that water has dynamic gameplay interactions such as collision-driven ripples or wakes. Those need to be traced through the guest/game simulation and render hooks before implementation.

## Development phases

### Phase 0 — Baseline and profiling

- Preserve the current default renderer output.
- Capture comparable screenshots and GPU timings on a fixed set of scenes: calm water, moving water, wet-looking reflective surfaces, character close-up, dense downtown view, and a skatepark.
- Record API, resolution, frame time, GPU and VRAM use, and any render fallback.
- Keep an A/B switch for every new effect.

### Phase 1 — Water reflections and surface response

- Calibrate SSR specifically for water rather than enabling the experimental global SSR path blindly.
- Improve confidence and edge fades, thickness/depth rejection, temporal stability if the renderer can support it, and fallback blending to the existing environment cube.
- Avoid reflection ghosting, streaks, flicker, and false hits around thin rails, fences, and skaters.
- Add roughness-aware reflection blur and Fresnel response where the captured material data supports it.
- Maintain the original water shader as the compatibility fallback.
- Validate both Direct3D 12 and Vulkan shader paths. HLSL changes require the matching precompiled SPIR-V artifacts to be regenerated with the project's established shader build process.

### Phase 2 — Water interactions

First trace whether reliable water-contact or collision events are exposed to the native renderer. Do not infer contact solely from screen pixels.

If suitable event data exists, prototype:
- Localized ripple rings from skater/object contact.
- Short-lived splash particles and small wake disturbances.
- Surface-normal/foam disturbances with distance- and speed-based scaling.
- Deterministic effect lifetimes and bounded per-frame budgets.

If reliable simulation events are not available, keep the first pass visual-only and document the limitation rather than presenting it as physical interaction.

### Phase 3 — World materials and lighting

- Improve roughness/normal/detail response for concrete, asphalt, brick, painted metal, glass, and wood.
- Preserve original texture artwork and decal placement.
- Add restrained macro-weathering and believable material variation without making every surface uniformly dirty.
- Tune shadows, GTAO, HDR exposure, bloom, haze, and sun shafts against fixed reference scenes.
- Avoid crushed shadows, excessive bloom, over-sharpening, and washed-out colors.

### Phase 4 — Maps and asset pipeline

- Inspect the supplied third-party map package only after the files are available and their formats/licensing are understood.
- Determine whether it contains source geometry, textures, or only a runtime-specific package.
- Build a reproducible conversion/import workflow before modifying map data.
- Keep proprietary game assets and third-party assets whose redistribution rights are unclear out of this public repository. Publish original tools, configuration, documentation, and patches instead.

### Phase 5 — Characters, clothing, and world detail

- Establish a testable asset replacement pipeline first.
- Upgrade a small representative set of assets before attempting a full-game replacement.
- Preserve rig, skeleton, UV, material, and animation compatibility.
- Validate in-game deformation, texture streaming, LODs, and memory use.

## Quality tiers (proposed)

These are target profiles, not settings already implemented.

| Tier | Intended use | Effects |
|---|---|---|
| Performance | Lower-end GPUs / high refresh | Existing water shading, reduced AO, conservative post effects |
| High | Main recommended profile | Tuned AO, stable water SSR where available, balanced shadows and HDR |
| Ultra | High-end GPUs | Higher reflection quality, higher-resolution AO, richer shadows and longer draw distance |

A feature should not be promoted to a default until image-quality and performance tests pass on both supported Windows graphics APIs.

## First engineering tasks

1. Establish repeatable before/after capture scenes and GPU timing.
2. Trace the existing SSR G-buffer, water reflectivity mask, depth handling, and composite pipeline end-to-end.
3. Reproduce and isolate the known SSR smearing/noise cases before changing shader parameters.
4. Identify whether water collision/contact information can be safely exposed to a bounded effects system.
5. Only then implement a narrowly scoped water improvement with a runtime toggle and fallback.

## Acceptance criteria

- No regression in normal Skate 3 water appearance when the new effect is disabled.
- Reflections fade cleanly at screen edges and where off-screen data is unavailable.
- No persistent ghost trails, severe streaking, or obvious self-reflection artifacts in tested scenes.
- Water surface disturbances are tied to real contact events if described as interactions.
- Direct3D 12 and Vulkan remain visually consistent within expected API differences.
- GPU cost is measured and documented for each quality tier.
- No copyrighted game dump, extracted commercial model, or unlicensed map asset is committed.
