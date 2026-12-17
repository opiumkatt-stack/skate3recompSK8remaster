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

Use tools/asset_inspector/sk8_asset_inspect.py on a local ZIP or extracted folder. The tool is read-only and does not extract or modify the package.

The Google Drive connector is not available in this workspace, and the shared Drive URL could not be fetched directly. The public Thunderstore page can be used to retrieve the same named package manually.

## Visual upgrade goals after compatibility is established

- Retain source geometry and Skate 3 map proportions as the baseline.
- Improve material response, surface roughness, normal detail and texture resolution.
- Refine selected hero assets (buildings, ledges, rails, stairs and waterfront details) without changing gameplay-critical silhouettes.
- Upgrade decals and weathering while retaining the recognizable graffiti, signs and color palette.
- Validate UVs, normal orientation, LODs, collision and streaming before expanding to the whole map.
