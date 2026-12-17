# SK8 Remaster: graphics and water development plan

This document tracks the visual direction, agreed requirements, and implementation order for the SK8 Remaster fork. It is a development plan, not a claim that the planned effects are already implemented.

## Agreed project requirements

- **Graphics target: Ultra.** The primary visual target is maximum practical fidelity for high-end PCs, with modern AAA-style materials, lighting, shadows, reflections, atmosphere, and detailed assets.
- **Water target: both appearance and interaction.** Improve reflections, transparency, surface response, ripples, splashes, and wakes. Neither reflections-only nor cosmetic-only water is sufficient as the final goal.
- **Art direction: Skate 3 remains recognizable.** Preserve its silhouettes, character proportions, animations, readable colors, graffiti, signage, and skate-video atmosphere. Modern rendering quality must enhance the original identity rather than replace it.
- **Scalability: retain fallbacks and lower-cost settings.** Ultra is the priority, but changes must remain switchable and have sensible lower-cost paths where practical. Avoid making unsupported claims about performance until measured on real hardware.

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

### Water-only SSR implementation (in this branch)

The renderer now has a separate experimental cvar, `skate3_native_render_scene_water_ssr`, in addition to the existing all-reflective-material toggle:

- Enabling the water-only cvar activates the existing SSR pass without enabling the glass SSR path.
- The reflection G-buffer capture is limited to water draw items when only the water cvar is enabled.
- Enabling the original global SSR cvar retains its previous behavior, including reflective glass and water.
- The new toggle defaults to **off**. This preserves existing visuals until the effect is validated in a real game scene.
- The existing environment-cube reflection remains the fallback for misses and off-screen content.

This is an integration switch, not a claim that reflection artifacts have already been eliminated. The dedicated switch captures the `water.flowing*` material family; the ocean surface and baked ocean horizon use different shader families and stay on their existing reflection path. The C++ changes still require compilation and in-game comparison on Direct3D 12 and Vulkan.

The Python source-contract tests now check that the water toggle remains opt-in and that the water-only path does not accidentally enable reflective glass or schedule the ocean/horizon families. These checks are source-level regression guards, not a substitute for compiling the C++ renderer or judging the image in-game.

## Development phases

### Phase 0 — Baseline and profiling

- Preserve the current default renderer output.
- Capture comparable screenshots and GPU timings on a fixed set of scenes: calm water, moving water, wet-looking reflective surfaces, character close-up, dense downtown view, and a skatepark.
- Record API, resolution, frame time, GPU and VRAM use, and any render fallback.
- Keep an A/B switch for every new effect.
- Establish an Ultra reference profile on high-end hardware before tuning the default values.

### Phase 1 — Water reflections and surface response (required)

- Calibrate SSR specifically for water rather than enabling the experimental global SSR path blindly.
- Improve confidence and edge fades, thickness/depth rejection, temporal stability if the renderer can support it, and fallback blending to the existing environment cube.
- Avoid reflection ghosting, streaks, flicker, and false hits around thin rails, fences, and skaters.
- Add roughness-aware reflection blur and Fresnel response where the captured material data supports it.
- Evaluate reflection quality at Ultra settings, including visible buildings, skaters, rails, sky and shoreline geometry reflected in water.
- Maintain the original water shader as the compatibility fallback.
- Validate both Direct3D 12 and Vulkan shader paths. HLSL changes require the matching precompiled SPIR-V artifacts to be regenerated with the project's established shader build process.

### Phase 2 — Water interactions (required)

First trace whether reliable water-contact or collision events are exposed to the native renderer. Do not infer contact solely from screen pixels.

If suitable event data exists, prototype:
- Localized ripple rings from skater/object contact.
- Short-lived splash particles and small wake disturbances.
- Surface-normal/foam disturbances with distance- and speed-based scaling.
- Distinct responses for light contact, fast movement, and larger object impacts where the game exposes enough information.
- Deterministic effect lifetimes and bounded per-frame budgets.

If reliable simulation events are not available, keep the first pass visual-only and document the limitation rather than presenting it as physical interaction. The final requirement remains contact-driven interactions once a safe event source is identified.

### Phase 3 — World materials and lighting

- Improve roughness/normal/detail response for concrete, asphalt, brick, painted metal, glass, and wood.
- Preserve original texture artwork and decal placement.
- Add restrained macro-weathering and believable material variation without making every surface uniformly dirty.
- Tune shadows, GTAO, HDR exposure, bloom, haze, and sun shafts against fixed reference scenes.
- Improve reflection and indirect-light response where supported by the renderer.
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
- Target high-detail materials and geometry on Ultra while preserving Skate 3's original proportions and recognizable styling.

## Quality tiers

Ultra is the agreed primary target. These profiles are proposed design targets, not settings already implemented.

| Tier | Intended use | Effects |
|---|---|---|
| Performance | Lower-end GPUs / high refresh | Existing water shading, reduced AO, conservative post effects |
| High | Strong mainstream PCs | Tuned AO, stable water SSR where available, balanced shadows and HDR |
| Ultra (priority) | High-end GPUs | Highest practical reflection quality, higher-resolution AO, richer shadows, longer draw distance, full material detail and enhanced atmosphere |

A feature should not be promoted to a default until image-quality and performance tests pass on both supported Windows graphics APIs. Ultra should be the visual reference profile; performance tiers should scale down from it without changing the game's art direction.

## First engineering tasks

1. Establish repeatable before/after capture scenes and GPU timing.
2. Trace the existing SSR G-buffer, water reflectivity mask, depth handling, and composite pipeline end-to-end.
3. Reproduce and isolate the known SSR smearing/noise cases before changing shader parameters.
4. Identify whether water collision/contact information can be safely exposed to a bounded effects system.
5. Implement a narrowly scoped water reflection improvement with a runtime toggle and fallback.
6. Prototype contact-driven ripple/splash/wake events once a reliable gameplay contact source is confirmed.

## Acceptance criteria

- No regression in normal Skate 3 water appearance when the new effect is disabled.
- Ultra profile is the primary visual reference for all comparisons.
- Reflections fade cleanly at screen edges and where off-screen data is unavailable.
- No persistent ghost trails, severe streaking, or obvious self-reflection artifacts in tested scenes.
- Water surface disturbances are tied to real contact events if described as interactions.
- Both water appearance/reflection upgrades and contact-driven interactions are required for the finished water overhaul.
- Direct3D 12 and Vulkan remain visually consistent within expected API differences.
- GPU cost is measured and documented for each quality tier; Ultra performance is not claimed until tested on hardware.
- No copyrighted game dump, extracted commercial model, or unlicensed map asset is committed.
