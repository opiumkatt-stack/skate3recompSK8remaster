from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from sk8_asset_inspect import detect_format, scan_target  # noqa: E402


class AssetInspectorTests(unittest.TestCase):
    def test_detects_texture_and_model_signatures(self) -> None:
        self.assertEqual(
            detect_format("texture.bin", b"DDS " + bytes(32)),
            "DirectDraw Surface texture",
        )
        self.assertEqual(
            detect_format("object.bin", b"glTF" + bytes(32)),
            "glTF binary model (GLB)",
        )

    def test_reports_conservative_extension_hints(self) -> None:
        self.assertEqual(
            detect_format("level.umap", b"unknown"),
            "Unreal map package candidate (opaque)",
        )
        self.assertEqual(
            detect_format("archive.pak", b"unknown"),
            "PAK container (format not confirmed)",
        )

    def test_reports_cas_and_toc_as_opaque_candidates(self) -> None:
        self.assertEqual(
            detect_format("archive.cas", b"unknown"),
            "CAS archive candidate (opaque; format not confirmed)",
        )
        self.assertEqual(
            detect_format("level.toc", b"unknown"),
            "TOC table candidate (opaque; schema not confirmed)",
        )

    def test_scans_zip_without_extracting(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            archive_path = root / "sample.zip"
            with ZipFile(archive_path, "w") as archive:
                archive.writestr("Maps/Water/normal.dds", b"DDS " + bytes(24))
                archive.writestr("Maps/Downtown/building.glb", b"glTF" + bytes(24))
                archive.writestr("README.txt", "sample package")

            report = scan_target(archive_path)
            self.assertEqual(report["container_type"], "zip")
            self.assertEqual(report["entries_scanned"], 3)
            self.assertEqual(report["extension_counts"][".dds"], 1)
            self.assertEqual(report["format_counts"]["DirectDraw Surface texture"], 1)
            self.assertFalse((root / "Maps").exists())

    def test_entry_limit_marks_report_as_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            archive_path = root / "sample.zip"
            with ZipFile(archive_path, "w") as archive:
                archive.writestr("one.txt", "1")
                archive.writestr("two.txt", "2")

            report = scan_target(archive_path, max_entries=1)
            self.assertEqual(report["entries_scanned"], 1)
            self.assertTrue(report["truncated"])

    def test_rejects_unsupported_input(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "sample.7z"
            path.write_bytes(b"not a zip")
            with self.assertRaises(ValueError):
                scan_target(path)


if __name__ == "__main__":
    unittest.main()
