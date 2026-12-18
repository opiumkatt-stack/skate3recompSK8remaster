# SK8 Remaster releases

[Open the GitHub Releases page](https://github.com/opiumkatt-stack/skate3recompSK8remaster/releases) for tagged downloads and release notes.

## v1.0.1

The Windows archive is built with Direct3D 12 and Vulkan enabled and includes the ReXGlue runtime DLL and launcher metadata. It does not include an ISO, extracted game files, title-update payloads, or replacement model/texture packs. The first-launch setup asks users to provide their own game image and title update.

This is a Windows-only package. The executable compiled successfully, but in-game startup, the setup wizard, renderer output, and graphics performance have not been validated. The optional path-tracing setting is a screen-space reflection experiment for visible glass and water; it is not full-scene hardware DXR/Vulkan ray tracing or global illumination. No complete model or texture upgrade pack is included.

AMD Radeon and NVIDIA GeForce users can select Direct3D 12 or Vulkan and use the shared Performance, Balanced, and Quality presets. No per-vendor tuning or performance claims are made.

## Distribution rules

Release archives and repository history must not contain the retail ISO, extracted game files, title-update payloads, copyrighted map/model/texture assets, or the supplied ReSkate package. Optional replacement packs remain user-local unless their contents have explicit redistribution rights; the repository can distribute original tools and compatible code.

Each release should identify the built platforms, setup requirements, graphics limitations, and known runtime issues. Attach checksums for downloadable archives and link the exact source tag. Do not claim GPU/API compatibility or runtime validation that has not been tested.
