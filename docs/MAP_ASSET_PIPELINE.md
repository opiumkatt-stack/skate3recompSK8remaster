# Skate 3 Improved map asset notes

## Source package

The public Thunderstore package is [333 / Skate 3 Improved](https://thunderstore.io/c/reskate/p/333/Skate_3_Improved/).
The latest version visible during this project review is **1.2.3**, uploaded December 1, 2026, with a displayed package size of approximately **1.1 GB**.

The package description says it contains original Skate 3 map geometry, props, DLC maps and original decals. It is a map mod for **ReSkate**, not a native Skate 3 Recomp asset bundle.

## Compatibility caution

Do not assume that a ReSkate package can be copied into Skate 3 Recomp. The two projects target different game/runtime asset pipelines. Before any extraction or conversion:

1. Inventory the package and identify its real file formats.
2. Identify which files are map geometry, textures, decals, collision, metadata, or runtime-specific package containers.
3. Confirm whether the package contains source interchange formats or opaque game packages.
4. Determine which map data can be translated to Skate 3 Recomp's existing custom-map/mesh pipeline.
5. Preserve original coordinates, UV layouts, collision, material IDs and map landmarks.

The package contains original Skate 3-derived content. Treat extracted map geometry, decals and textures as copyrighted game assets: do not commit or redistribute them in this public repository unless the rights holder explicitly permits it. Publish conversion code, format documentation and original modifications instead.

## Local inspection

The supplied `Skate_3_Improved-1.2.3.zip` was inventoried locally with `tools/asset_inspector/sk8_asset_inspect.py`. The tool read the ZIP directory and file signatures without extracting or modifying the package.

The archive contains 123 files (about 1.2 GiB uncompressed): two `.cas` containers, four `.toc` tables, 90 PNG images, 17 Lua scripts, five JSON files, and a small number of other metadata files. The PNG files are map-editor preview thumbnails and an icon. The map geometry and runtime assets are inside opaque CAS/TOC containers; there are no standalone FBX, OBJ, glTF, GLB, or Blender model files to import directly. The package metadata names the map `Skate3Improved` and requires the `skate.` game with ReSkate.

The manifest has no license field. The archive also includes original Skate 3-derived game content, so its CAS/TOC data and preview art must stay out of this public repository. This inventory does not establish that the binary containers can be converted to Skate 3 Recomp formats. A format-specific, rights-cleared extraction/conversion path is still required before any map model can be upgraded.

The renderer now has an optional user-local OBJ replacement path for a narrow class of rigid world meshes. It is not a ReSkate `.cas`/`.toc` importer and does not convert the supplied map package. See [graphics profiles and local overrides](GRAPHICS_PROFILES.md) for the current restrictions and file layout.

See [ASSET_PACKAGE_1.2.3_INSPECTION.md](ASSET_PACKAGE_1.2.3_INSPECTION.md) for the recorded inventory and next compatibility checks. The asset inspector remains read-only and does not extract or modify the package.

## Visual upgrade goals after compatibility is established

- Retain source geometry and Skate 3 map proportions as the baseline.
- Improve material response, surface roughness, normal detail and texture resolution.
- Refine selected hero assets (buildings, ledges, rails, stairs and waterfront details) without changing gameplay-critical silhouettes.
- Upgrade decals and weathering while retaining the recognizable graffiti, signs and color palette.
- Validate UVs, normal orientation, LODs, collision and streaming before expanding to the whole map.
