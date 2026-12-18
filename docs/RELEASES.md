# SK8 Remaster releases

[Open the GitHub Releases page](https://github.com/opiumkatt-stack/skate3recompSK8remaster/releases) for tagged downloads and release notes.

## Current status

The [v0.1.0-preview.1 source release](https://github.com/opiumkatt-stack/skate3recompSK8remaster/releases/tag/v0.1.0-preview.1) is an experimental source snapshot. It has no prebuilt executable. The local Windows `RelWithDebInfo` executable compiled and linked with D3D12/Vulkan enabled, and the SSR/path-tracing shaders compiled for D3D12 and Vulkan, but the game has not been launched in-game and image quality has not been validated. The ray effects are depth-buffer screen-space approximations, not hardware DXR/Vulkan RT. Full model/texture upgrades are not included.

## What a release will contain

- Source code tagged to the exact release commit; GitHub provides its generated source archives.
- Platform binaries only after the platform build and startup path are verified.
- Release notes naming the renderer changes, known issues, and tested API/GPU/driver combinations.
- Checksums for downloadable archives.
- Setup instructions that ask users to provide their own Skate 3 ISO and required title update files.

Release archives and repository history must not contain the retail ISO, extracted game files, copyrighted map/model/texture assets, or the supplied ReSkate package. Optional replacement packs will stay user-local unless their contents have explicit redistribution rights; the repository can distribute original tools and compatible code.

## Release checklist

1. Build the tagged source with the documented toolchain and the user's required local game inputs.
2. Confirm the build does not stage game files or local overrides into the release archive.
3. Smoke-test ISO setup and game startup on each published platform.
4. For Windows graphics changes, test Direct3D 12 and Vulkan on both Radeon and GeForce hardware before making vendor-specific performance claims.
5. Record known visual issues, frame-time measurements, and tested driver versions in the release notes.
6. Attach checksums and link the source tag.

The preview release is source-only and does not claim to be a tested, ready-to-play binary. Future packaged releases should meet the checklist above.
