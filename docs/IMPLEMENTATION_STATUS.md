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
- Design documents record the Ultra visual target, water reflection/interaction requirements, map-package compatibility constraints, and the iPod port blockers.

## Verification completed

- GitHub Actions Python test workflow passed on commit `b863ef70f6c1db2255fe9187e9bb5a56c79235af`.
- The PR branch is ahead of `main` and has no merge-base divergence.
- The draft PR is currently reported mergeable by GitHub.

## Not yet implemented or verified

- The C++ renderer changes have **not** been compiled.
- Water SSR has **not** been visually tested on Direct3D 12 or Vulkan; reflection stability, smearing, edge fades and GPU cost are unverified.
- Collision-driven ripples, splashes and wakes are **not implemented**. The current source inspection did not identify a verified water-contact event interface that can safely trigger effects; this requires additional gameplay-hook/reverse-engineering work.
- No general graphics asset replacement, new map geometry, higher-resolution textures, clothing replacement, or character model upgrade has been implemented yet.
- The supplied Skate 3 Improved 1.2.3 ReSkate ZIP has been received and read-only inventoried. It contains opaque CAS/TOC runtime containers, preview PNGs, Lua scripts, and metadata, but no standalone interchange meshes. No assets were extracted or added to Git. A rights-cleared format conversion path for Recomp has not been established.
- The custom iPod is not implemented. The candidate public custom-player branch is heavily diverged from this base and depends on SDK APIs absent from this fork's current SDK. No top-level license was found for its new custom-player contributions, so those changes must not be copied until licensing/permission is clarified. A clean implementation and compatible decoder hook are still required.
- The physical handheld iPod model and pull-out/put-away animation are a separate, unimplemented gameplay/character-animation milestone.
- No Windows executable has been built or tested here because the project requires the user's own game dump and Title Update 3 package.

## Required next verification inputs

1. A local copy of the Skate 3 Improved ZIP (or extracted package folder) for read-only inventory.
2. A Windows build environment with Clang, CMake, Ninja, a legally obtained Skate 3 game dump and the supported TU3 files.
3. A reproducible in-game water scene on both graphics APIs, with screenshots and GPU timings.
4. A verified gameplay contact/collision callback or sufficient source/guest-data evidence to add one safely.
5. Licensing permission for third-party iPod additions, or a clean-room implementation that does not copy them.
