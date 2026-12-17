#!/usr/bin/env python3
"""Read-only inventory for ZIP packages and extracted asset directories.

The tool never extracts archives or changes the input. It reads at most 4 KiB
from each file to identify common media/model signatures.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from collections import Counter
from pathlib import Path
from typing import BinaryIO
from zipfile import BadZipFile, ZipFile


HEADER_BYTES = 4096
DEFAULT_MAX_ENTRIES = 100_000
DEFAULT_SAMPLE_LIMIT = 100

SIGNATURES = (
    (b"DDS ", "DirectDraw Surface texture"),
    (b"\x89PNG\r\n\x1a\n", "PNG image"),
    (b"\xff\xd8\xff", "JPEG image"),
    (b"glTF", "glTF binary model (GLB)"),
    (b"Kaydara FBX Binary  ", "FBX binary model"),
    (b"\xabKTX 11\xbb\r\n\x1a\n", "KTX 1 texture"),
    (b"\xabKTX 20\xbb\r\n\x1a\n", "KTX 2 texture"),
    (b"OggS", "Ogg audio"),
    (b"fLaC", "FLAC audio"),
    (b"ID3", "MP3 audio with ID3 tag"),
)

EXTENSION_HINTS = {
    ".pak": "PAK container (format not confirmed)",
    ".cas": "CAS archive candidate (opaque; format not confirmed)",
    ".toc": "TOC table candidate (opaque; schema not confirmed)",
    ".uasset": "Unreal asset package candidate (opaque)",
    ".umap": "Unreal map package candidate (opaque)",
    ".fbx": "FBX model candidate (header not confirmed)",
    ".obj": "Wavefront OBJ model candidate",
    ".gltf": "glTF JSON model candidate",
    ".glb": "GLB model candidate (header not confirmed)",
    ".blend": "Blender project candidate",
    ".dds": "DDS texture candidate (header not confirmed)",
    ".ktx": "KTX texture candidate (header not confirmed)",
    ".png": "PNG image candidate (header not confirmed)",
    ".jpg": "JPEG image candidate (header not confirmed)",
    ".jpeg": "JPEG image candidate (header not confirmed)",
    ".tga": "TGA image candidate (header not confirmed)",
    ".bmp": "BMP image candidate (header not confirmed)",
    ".exr": "OpenEXR image candidate",
    ".hdr": "Radiance HDR image candidate",
    ".wav": "WAV audio candidate",
    ".mp3": "MP3 audio candidate",
    ".ogg": "Ogg audio candidate",
    ".flac": "FLAC audio candidate",
}


def extension_of(name: str) -> str:
    suffix = Path(name).suffix.lower()
    return suffix if suffix else "[no extension]"


def detect_format(name: str, header: bytes) -> str:
    """Return a conservative format label based on magic bytes, then extension."""
    for signature, label in SIGNATURES:
        if header.startswith(signature):
            return label

    if len(header) >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WAVE":
        return "WAVE audio"
    if len(header) >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WEBP":
        return "WebP image"
    if header.startswith(b"Kaydara FBX Binary"):
        return "FBX binary model"

    extension = extension_of(name)
    if extension == ".fbx" and header.lstrip().startswith(b"; FBX"):
        return "FBX ASCII model"
    if extension == ".obj" and any(
        line.startswith((b"v ", b"vt ", b"vn ", b"f ")) for line in header.splitlines()
    ):
        return "Wavefront OBJ model"
    if extension == ".gltf":
        stripped = header.lstrip()
        if stripped.startswith((b"{", b"[")):
            return "glTF JSON model"
    return EXTENSION_HINTS.get(extension, "Unknown / opaque file")


def read_header(stream: BinaryIO) -> bytes:
    return stream.read(HEADER_BYTES)


def scan_zip(path: Path, max_entries: int) -> dict[str, object]:
    entries: list[dict[str, object]] = []
    total_bytes = 0
    truncated = False

    try:
        with ZipFile(path, "r") as archive:
            for info in archive.infolist():
                if info.is_dir():
                    continue
                if len(entries) >= max_entries:
                    truncated = True
                    break
                # Do not extract. Reading a short prefix is enough for signatures.
                try:
                    with archive.open(info, "r") as stream:
                        header = read_header(stream)
                except (OSError, BadZipFile, RuntimeError):
                    label = "Unreadable ZIP member"
                else:
                    label = detect_format(info.filename, header)
                entries.append({
                    "path": info.filename,
                    "size_bytes": int(info.file_size),
                    "extension": extension_of(info.filename),
                    "detected_format": label,
                })
                total_bytes += int(info.file_size)
    except (BadZipFile, OSError) as exc:
        raise ValueError(f"Cannot read ZIP archive: {exc}") from exc

    return {
        "source": str(path),
        "container_type": "zip",
        "entries_scanned": len(entries),
        "truncated": truncated,
        "total_uncompressed_bytes": total_bytes,
        "entries": entries,
    }


def scan_directory(path: Path, max_entries: int) -> dict[str, object]:
    entries: list[dict[str, object]] = []
    total_bytes = 0
    truncated = False

    for root, dirs, files in os.walk(path, followlinks=False):
        root_path = Path(root)
        dirs[:] = [
            name for name in dirs
            if not (root_path / name).is_symlink()
        ]
        for filename in files:
            file_path = root_path / filename
            if file_path.is_symlink() or not file_path.is_file():
                continue
            if len(entries) >= max_entries:
                truncated = True
                break
            try:
                size = file_path.stat().st_size
                with file_path.open("rb") as stream:
                    header = read_header(stream)
                label = detect_format(file_path.name, header)
            except OSError:
                size = 0
                label = "Unreadable file"
            relative = file_path.relative_to(path).as_posix()
            entries.append({
                "path": relative,
                "size_bytes": int(size),
                "extension": extension_of(filename),
                "detected_format": label,
            })
            total_bytes += int(size)
        if truncated:
            break

    return {
        "source": str(path),
        "container_type": "directory",
        "entries_scanned": len(entries),
        "truncated": truncated,
        "total_uncompressed_bytes": total_bytes,
        "entries": entries,
    }


def scan_target(target: Path, max_entries: int = DEFAULT_MAX_ENTRIES) -> dict[str, object]:
    if max_entries < 1:
        raise ValueError("--max-entries must be at least 1")
    if not target.exists():
        raise ValueError(f"Input does not exist: {target}")
    if target.is_dir():
        result = scan_directory(target, max_entries)
    elif target.is_file() and target.suffix.lower() == ".zip":
        result = scan_zip(target, max_entries)
    else:
        raise ValueError("Input must be a directory or a .zip archive")

    entries = result["entries"]
    assert isinstance(entries, list)
    result["extension_counts"] = dict(sorted(Counter(
        item["extension"] for item in entries
    ).items()))
    result["format_counts"] = dict(sorted(Counter(
        item["detected_format"] for item in entries
    ).items()))
    return result


def human_size(value: int) -> str:
    size = float(value)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if size < 1024.0 or unit == "TiB":
            return f"{size:.1f} {unit}"
        size /= 1024.0
    return f"{size:.1f} TiB"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Read-only inventory of a ZIP package or extracted asset directory."
    )
    parser.add_argument("target", type=Path, help="ZIP archive or extracted directory")
    parser.add_argument("--json", action="store_true", help="write full inventory as JSON")
    parser.add_argument(
        "--max-entries", type=int, default=DEFAULT_MAX_ENTRIES,
        help=f"maximum entries to inspect (default: {DEFAULT_MAX_ENTRIES})",
    )
    parser.add_argument(
        "--sample-limit", type=int, default=DEFAULT_SAMPLE_LIMIT,
        help=f"maximum example file paths in text mode (default: {DEFAULT_SAMPLE_LIMIT})",
    )
    args = parser.parse_args(argv)

    try:
        report = scan_target(args.target, args.max_entries)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    if args.json:
        print(json.dumps(report, indent=2))
        return 0

    print(f"Source: {report['source']}")
    print(f"Container: {report['container_type']}")
    print(f"Files inspected: {report['entries_scanned']}")
    print(f"Uncompressed size: {human_size(int(report['total_uncompressed_bytes']))}")
    if report["truncated"]:
        print("NOTE: entry limit reached; this report is partial.")

    print("\nExtensions:")
    for extension, count in report["extension_counts"].items():
        print(f"  {extension:16} {count:>8}")

    print("\nDetected formats:")
    for label, count in report["format_counts"].items():
        print(f"  {count:>8}  {label}")

    print("\nExample paths:")
    for item in report["entries"][:max(0, args.sample_limit)]:
        print(f"  {item['path']}  [{item['detected_format']}]")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
