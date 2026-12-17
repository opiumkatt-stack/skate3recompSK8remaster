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
- A reusable HLSL screen-space ray-query API powers the D3D12 SSR shader and reports hit, miss, screen-exit, and thickness-reject results with hit UV/depth data. Vulkan retains the equivalent prior ray-march implementation in its checked-in SPIR-V blob; the new helper is not yet represented there.
- The Recomp Launcher exposes Direct3D 12/Vulkan selection and an optional local asset override switch for Windows.
- The F12 renderer panel offers Performance, Balanced, Quality, and Max/photo presets using existing renderer cvars; the presets are vendor-neutral for AMD and NVIDIA GPUs.
- Ctrl+Shift+I opens a local SkatePod overlay with music-folder scanning, a track list, playback controls, volume, keyboard controls, and SDL audio output. WAV decoding is available on desktop builds; Windows additionally attempts MP3/FLAC decoding through Windows Media Foundation.
- Release, graphics compatibility, and local asset handling requirements are documented.

## Verification completed

- GitHub Actions Python test workflow passed on commit `b863ef70f6c1db2255fe9187e9bb5a56c79235af`.
- The PR branch is ahead of `main` and has no merge-base divergence.
- The draft PR is currently reported mergeable by GitHub.

## Not yet implemented or verified

- The C++ changes, including renderer presets and the SkatePod overlay/audio path, have **not** been compiled.
- The shared screen-space ray-query shader has **not** been compiled or visually tested, and the Vulkan SPIR-V blob has not been regenerated to call the new helper. It traces against the current depth buffer only. Hardware DXR/Vulkan acceleration structures and path tracing remain unimplemented because the branch's shared RHI does not expose those interfaces.
- Water SSR has **not** been visually tested on Direct3D 12 or Vulkan; reflection stability, smearing, edge fades and GPU cost are unverified.
- Collision-driven ripples, splashes and wakes are **not implemented**. The current source inspection did not identify a verified water-contact event interface that can safely trigger effects; this requires additional gameplay-hook/reverse-engineering work.
- The local asset override code has **not** been compiled or exercised in-game. Model imports are limited to a single opaque rigid world mesh with one triangle-list draw, unchanged index count, and vertices inside the original bounds; it does not update collision or support skaters, cloth, transparency, or multi-material meshes.
- No model or texture assets are supplied. No automatic upscaling or one-click conversion of the user's ISO or the ReSkate map has been implemented.
- The supplied Skate 3 Improved 1.2.3 ReSkate ZIP has been received and read-only inventoried. It contains opaque CAS/TOC runtime containers, preview PNGs, Lua scripts, and metadata, but no standalone interchange meshes. No assets were extracted or added to Git. A rights-cleared format conversion path for Recomp has not been established.
- The SkatePod is currently a 2D ImGui overlay, not an in-world handheld model. It displays track filenames as titles; embedded artist/title metadata is not parsed. Windows MP3/FLAC playback depends on a compatible Media Foundation decoder being available on the user's system.
- The physical handheld model, hand attachment, pull-out/put-away animation, and controller browsing are not implemented; they need character attachment/animation hooks and model assets.
- No Windows executable has been built here. The pinned SDK submodule is initialized, but this checkout has not been configured with the extracted game dump and supported Title Update 3 build inputs; the Windows toolchain status is also unverified.

## Required next verification inputs

1. Configure the documented Windows toolchain and build this branch with a legally obtained Skate 3 game dump and supported TU3 files.
2. Load sample user-created BMP and compatible OBJ overrides; verify fallback behavior, mip levels, mesh bounds, culling, material response, and memory on both Direct3D 12 and Vulkan.
3. Test water SSR in a repeatable in-game scene on both graphics APIs and capture screenshots and GPU timings.
4. A verified gameplay contact/collision callback or sufficient source/guest-data evidence to add water interactions safely.
5. Licensing permission for third-party iPod additions, or a clean-room implementation that does not copy them.
