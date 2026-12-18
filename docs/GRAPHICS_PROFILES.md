# Graphics profiles and local asset overrides

This page describes the graphics options that exist in the current fork and the safe starting point for AMD and NVIDIA Windows systems. The renderer remains opt-in where a feature is experimental; this page does not mark unimplemented work as shipped.

## AMD and NVIDIA graphics options

Windows builds can select Direct3D 12 or Vulkan through the Recomp Launcher or the game's Video settings. Both APIs are available to Radeon and GeForce GPUs. This fork has not collected comparative benchmarks across AMD and NVIDIA hardware, so it does not force an API based on the detected vendor.

| Starting point | API | When to try it |
| --- | --- | --- |
| Recommended | Direct3D 12 | First launch on Windows; this is the current Windows default. |
| Compatibility comparison | Vulkan | Try this if Direct3D 12 has a driver-specific crash, rendering issue, or poor frame pacing. |

Use the same resolution and in-game quality settings while comparing APIs. Record GPU model, driver version, API, resolution scale, MSAA, and frame time when reporting a result. Linux uses Vulkan and macOS uses Vulkan through MoltenVK.

The current native renderer already exposes resolution scale, MSAA, sun shadows, ambient occlusion, HDR/bloom, haze, draw distance, and experimental screen-space reflections. A practical starting point is to keep the original baked lightmaps enabled, begin with the default resolution scale and MSAA, then lower resolution scale or MSAA if GPU time is too high. Enable experimental reflections only after checking the scene for artifacts.

The first-launch **Graphics quality preset** setting offers Balanced (recommended), Performance, Quality, or Use app settings. The F12 **Image quality** panel also has Performance, Balanced, Quality, and Max/photo presets. These change existing native renderer cvars live and use the same values on AMD and NVIDIA hardware. Max/photo temporarily saves and restores the previous quality values; the other presets intentionally set a concrete starting point for their tier. Compare Direct3D 12 and Vulkan on the same scene if a driver behaves differently.

The first-launch **Experimental screen-space reflections** setting keeps reflections off by default and can enable the existing reflective-glass pass or the separate flowing-water pass. It is depth-buffer screen-space tracing and may show edge, occlusion, or motion artifacts.

The first-launch **Experimental screen-space path tracing** setting enables a separate stochastic, up-to-three-bounce reflection path on captured glass and water. It traces the current depth buffer and samples pre-tonemap HDR color. It cannot see off-screen or hidden objects, does not trace every material, and has no temporal accumulation or denoiser. It is not full-scene path tracing and does not use DXR, Vulkan ray-tracing extensions, or RT cores. Leave it off if depth-edge artifacts or GPU cost are noticeable.

There is no DLSS or FSR integration in this fork. Vendor-specific AI upscaling and frame generation are not implied by the API selector.

## Optional user-local asset replacements

The renderer can optionally replace decoded 2D game textures with user-created BMPs and compatible rigid world meshes with Wavefront OBJ files. The feature is off by default and does not edit the ISO, extracted game directory, or source repository.

1. In the Recomp Launcher, enable **Load optional local graphics replacements**. The same setting can be enabled in `skate3.toml` with `skate3_native_render_scene_asset_overrides = true`.
2. Start the game and inspect the renderer log for lines like `texture override key=0123456789ABCDEF` and `model override key=0123456789ABCDEF`.
3. Create `mods/sk8remaster/textures` and `mods/sk8remaster/models` beside the application, or set `skate3_native_render_scene_override_root` to a custom folder.
4. For textures, place a 24-bit or 32-bit uncompressed BMP named `<16-digit-key>.bmp` in `textures`. For example: `mods/sk8remaster/textures/0123456789ABCDEF.bmp`.
5. For a model, place `<16-digit-key>.obj` in `models`. The first loader supports a single rigid, opaque, non-skinned world mesh with one triangle-list draw. It keeps the original material, transform, and collision; supplies new positions, UVs, normals, and triangle indices; requires the same triangle-index count and vertices within the original bounds; and allows up to 65,535 replacement vertices. OBJ faces must be triangles. Export in the mesh's original local coordinate system and scale. The original baked lightmap is skipped because its UV unwrap does not match replacement geometry.
6. Restart the game after replacing a file. Texture mipmaps are generated during load. Invalid or incompatible files fall back to the original game asset.

Texture files are limited to 8192 pixels per dimension and 64 MiB of decoded RGBA data. Model replacements are matched by a content key computed from the original mesh buffers; keys may change if the game changes that mesh. Use keys from the current build's log. These checks deliberately limit the first model path to compatible replacements; it does not change collision or add larger bounds.

The local loader does not convert the ReSkate `.cas`/`.toc` map package or install an upscaled pack during ISO extraction. The supplied Skate 3 Improved package is documented in [the local package inspection](ASSET_PACKAGE_1.2.3_INSPECTION.md). The current setup extracts the user's ISO locally; no extracted assets are placed in this repository. The launcher switch enables loading replacements when a user has created a compatible local pack; it does not generate one.

## Lighting and ray tracing status

The native renderer preserves the game's baked lightmaps and adds real-time sun shadows, GTAO, HDR/bloom, and experimental screen-space reflection and path-tracing passes. The D3D12 and Vulkan shaders use the same [`SkateTraceScreenRay` API](RAY_QUERY_API.md) source; Vulkan consumes its checked-in SPIR-V compilation. These passes trace against the current depth buffer and only see content present on screen.

This is software screen-space tracing, not DXR or Vulkan ray-tracing-pipeline support. The optional path mode is limited to stochastic specular bounces on captured glass and water; the fork does not build hardware acceleration structures or trace the full scene. Full-scene hardware ray tracing needs acceleration-structure support in the shared RHI, an asset/geometry lifetime model for streamed meshes, matching D3D12 and Vulkan paths, and denoising/temporal validation. The renderer retains the original baked lighting and raster/shadow path as the normal fallback.
