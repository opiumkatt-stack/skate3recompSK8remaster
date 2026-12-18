# SK8 Remaster implementation status

Last reviewed: 2026-12-17

This branch is active development work, not a finished mod or a release build.

## Implemented in the current draft PR

- A separate `skate3_native_render_scene_water_ssr` runtime toggle was added to the native renderer.
- The dedicated path activates the existing SSR pass without enabling the broad glass-reflection path.
- The water-only path captures the `water.flowing*` material family; the ocean surface and baked horizon reflection retain their distinct existing shader paths.
- The new toggle is off by default, preserving the current output until the feature is compiled and visually validated.
- A read-only ZIP/directory asset inventory utility was added, with conservative file-signature guesses and tests.
- A GitHub Actions workflow runs the Python inventory tests and static water-SSR source-contract checks.
- An opt-in local texture override loader accepts bounded 24/32-bit uncompressed BMP files, builds mip chains, and leaves the ISO and extracted game files untouched.
- An opt-in Wavefront OBJ loader handles a restricted compatible class of static, rigid world meshes while preserving their existing draw count, material, world transform, and collision.
- A reusable HLSL screen-space ray-query API powers the D3D12 reflection shader and reports hit, miss, screen-exit, and thickness-reject results with hit UV/depth data. The Vulkan SPIR-V reflection blobs are regenerated from that same HLSL source.
- An optional three-bounce, stochastic screen-space specular path mode now traces the captured reflective surfaces against the current depth/HDR planes. The launcher exposes it separately from single-bounce SSR, and D3D12 HLSL plus Vulkan SPIR-V are updated from the same shader source.
- The Recomp Launcher exposes Direct3D 12/Vulkan selection, a Balanced-first quality preset, opt-in screen-space reflection and path-tracing settings, opt-in local asset replacements, and an opt-in SkatePod switch for Windows.
- The F12 renderer panel offers Performance, Balanced, Quality, and Max/photo presets using existing renderer cvars; the presets are vendor-neutral for AMD and NVIDIA GPUs.
- The local SkatePod overlay is opt-in through the Recomp Launcher. Once enabled, Ctrl+Shift+I opens its music-folder scanner, track list, playback controls, volume and SDL audio output. WAV decoding is available on desktop builds; Windows additionally attempts MP3/FLAC decoding through Windows Media Foundation.
- Release, graphics compatibility, and local asset handling requirements are documented.

## Verification completed

- GitHub Actions Python test workflow passed on commit `b863ef70f6c1db2255fe9187e9bb5a56c79235af`.
- A Windows `RelWithDebInfo` executable built and linked with Clang/MSVC using the supplied retail ISO and the project's verified TU3 payloads. D3D12 and Vulkan backends were enabled in this build. The ISO, extracted files, TU3 package, and build output are local and remain outside Git history.
- The SkatePod/app and local texture/model override changes compiled as part of the Windows executable. The build surfaced and fixed the cvar linkage, Windows Media Foundation stream-selection, and BMP buffer declaration errors.
- The PR branch is ahead of `main` and has no merge-base divergence.
- The draft PR is currently reported mergeable by GitHub.

## Not yet implemented or verified

- The Windows executable has not been launched in-game. Startup, setup, playback, local replacements, and graphics behavior remain unverified at runtime.
- The launcher selections are static config choices; no live GPU vendor detection or per-vendor tuning is implemented. The shared preset values are the same on AMD and NVIDIA.
- The new path-tracing shader and updated Vulkan SPIR-V compile, but have **not** been visually tested in-game. It is screen-space reflection path tracing for selected glass/water materials only: paths miss off-screen/occluded geometry, infer bounce normals from depth, use the HDR color plane for radiance, and have no temporal accumulation or denoiser.
- Hardware DXR/Vulkan ray-tracing pipelines and acceleration structures remain unimplemented because the branch's shared RHI does not expose those interfaces. The optional effect does not use RT cores.
- Water SSR and screen-space path tracing have **not** been visually tested on Direct3D 12 or Vulkan; reflection stability, depth-edge artifacts and GPU cost are unverified.
- Collision-driven ripples, splashes and wakes are **not implemented**. The current source inspection did not identify a verified water-contact event interface that can safely trigger effects; this requires additional gameplay-hook/reverse-engineering work.
- The local asset override code has compiled but has not been exercised in-game. Model imports are limited to a single opaque rigid world mesh with one triangle-list draw, unchanged index count, and vertices inside the original bounds; it does not update collision or support skaters, cloth, transparency, or multi-material meshes.
- No model or texture assets are supplied. No automatic upscaling or one-click conversion of the user's ISO or the ReSkate map has been implemented.
- The supplied Skate 3 Improved 1.2.3 ReSkate ZIP has been received and read-only inventoried. It contains opaque CAS/TOC runtime containers, preview PNGs, Lua scripts, and metadata, but no standalone interchange meshes. No assets were extracted or added to Git. A rights-cleared format conversion path for Recomp has not been established.
- The SkatePod is currently a 2D ImGui overlay, not an in-world handheld model. It displays track filenames as titles; embedded artist/title metadata is not parsed. Windows MP3/FLAC playback depends on a compatible Media Foundation decoder being available on the user's system.
- The physical handheld model, hand attachment, pull-out/put-away animation, and controller browsing are not implemented; they need character attachment/animation hooks and model assets.
- The `v1.0.1` Windows package is built from the tagged source and includes the ReXGlue runtime DLL. It excludes the retail ISO, extracted game files, title-update payloads, and replacement asset packs. In-game startup, setup, and graphics remain unverified, so the package is not described as a tested ready-to-play build.

## Required next verification inputs

1. Launch the local executable with the extracted user ISO and verified TU3 payload; validate setup and startup on Direct3D 12 and Vulkan.
2. Load sample user-created BMP and compatible OBJ overrides; verify fallback behavior, mip levels, mesh bounds, culling, material response, and memory on both APIs.
3. Test water SSR in a repeatable in-game scene on both graphics APIs and capture screenshots and GPU timings.
4. Build a rights-cleared, broad asset conversion/upscaling path; the current loader does not create upgraded models or textures.
5. Add full-scene hardware ray tracing only after the shared RHI and streamed geometry support matching D3D12/Vulkan acceleration structures; the screen-space effect is not a substitute for that work.
