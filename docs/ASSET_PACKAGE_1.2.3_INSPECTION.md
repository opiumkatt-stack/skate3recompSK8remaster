# Skate 3 Improved 1.2.3 package inspection

## Result

The supplied Thunderstore ZIP was inspected locally with the repository's read-only asset inventory tool. It is a ReSkate map package, not an interchange folder containing directly importable models.

| Finding | Result |
|---|---|
| Archive entries | 123 files |
| Uncompressed size | About 1.2 GiB |
| Runtime containers | 2 `.cas` files and 4 `.toc` files |
| Other contents | 90 PNG previews/icons, 17 Lua scripts, 5 JSON files, and metadata |
| Standalone model files | None found (`.fbx`, `.obj`, `.gltf`, `.glb`, `.blend`) |
| Map identifier | `dingolevel_reskate_skate3improved` |
| Runtime requirement | `skate.` with ReSkate |
| Package license field | None in `manifest.json` |

The large content files are `Win32/configurations/layout/defaultinstallpackage/cas_01.cas` (1,312,462,631 bytes) and `Win32/configurations/layout/initialinstallpackage/cas_01.cas` (10,129,810 bytes). The package also includes a map-specific TOC at `Win32/levels/game/dingolevel_reskate_skate3improved/dingolevel_reskate_skate3improved.toc` (6,877,172 bytes). The `.cas` and `.toc` contents were not extracted or decoded in this inventory. The inspector now labels these extensions as opaque CAS/TOC candidates; it does not claim that their internal formats have been validated.

The PNG files are under the package's preview and icon paths, not a loose world-texture directory. Package documentation describes the map geometry and Skate 3-derived props as original game assets. The archive also contains ReSkate plugin code and runtime metadata. Neither those assets nor the package's proprietary content belong in this public fork without explicit redistribution rights.

## Compatibility conclusion

There is no individual 3D model in the archive that can be pulled out as an FBX/OBJ and improved directly. The map is delivered as opaque runtime containers for ReSkate's `skate.` target. This inventory does not prove the exact internal CAS/TOC record format or provide a conversion route to Skate 3 Recomp's custom-map buffers.

External format research found the public `frostbite-formats` Rust library, which targets the Frostbite build of `skate.` and reads TOCs, CAS blocks and MeshSet resource records. Its documentation explicitly says it does not decode vertex or pixel payloads, and the repository is GPL-3.0-or-later. It is therefore a useful format reference, not a dependency or a ready-made mesh exporter for this BSD-licensed fork.

The next safe engineering step is to identify the exact container format/version and determine whether its mesh and texture records can be read under the package's license and translated into Recomp's supported map pipeline. Any converter should emit user-local files and keep the source game and mod assets out of Git. Until that route exists, the package can inform compatibility research but cannot be used as a ready-to-import Recomp map upgrade.

## Reproduce the inventory

From the repository root, with the ZIP available locally:

```powershell
python tools/asset_inspector/sk8_asset_inspect.py "C:\path\to\Skate_3_Improved-1.2.3.zip" --max-entries 200
```

The inspector reads ZIP entries and a small signature prefix. It does not extract or alter archive contents.
