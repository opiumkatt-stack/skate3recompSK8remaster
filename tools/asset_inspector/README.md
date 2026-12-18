# SK8 Remaster asset inspector

A read-only helper for inventorying the supplied Skate 3 Improved map package
or an extracted asset directory before choosing conversion tools.

## Run

~~~powershell
python tools/asset_inspector/sk8_asset_inspect.py "C:\path\to\Skate_3_Improved.zip"
python tools/asset_inspector/sk8_asset_inspect.py "C:\path\to\Skate_3_Improved.zip" --json > asset_inventory.json
python tools/asset_inspector/sk8_asset_inspect.py "C:\path\to\extracted_assets" --max-entries 200000
~~~

## What it does

- Lists paths, file extensions, sizes and conservative format guesses.
- Detects common texture/model signatures (DDS, PNG, JPEG, GLB, FBX, KTX, audio).
- Marks opaque packages such as .pak, .cas, .toc, .uasset and .umap as candidates only.
- Can scan a ZIP or extracted directory.
- Reads only the first 4 KiB of each file for format detection.
- Never extracts files, writes into the archive, or modifies the source directory.

## Limitations

- This is an inventory tool, not a model extractor or converter.
- It does not unpack 7z/RAR/PAK/Unreal package formats.
- Extension-based labels are hints, not format verification.
- Use it on a local copy of the asset package. Keep proprietary game assets and
  third-party assets with unclear redistribution rights out of this repository.

## Tests

~~~powershell
python -m unittest discover -s tools/asset_inspector/tests -v
~~~
