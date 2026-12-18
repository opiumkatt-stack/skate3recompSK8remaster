from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[3]


class WaterSsrSourceContractTests(unittest.TestCase):
    def test_water_toggle_is_opt_in(self) -> None:
        scene = (ROOT / "src" / "skate3_native_scene.cpp").read_text(encoding="utf-8")
        match = re.search(
            r'REXCVAR_DEFINE_BOOL\(\s*skate3_native_render_scene_water_ssr,\s*(true|false)',
            scene,
        )
        self.assertIsNotNone(match, "water SSR cvar must be declared")
        self.assertEqual(match.group(1), "false", "water SSR must remain opt-in until in-game validation")

    def test_water_toggle_is_declared_and_part_of_activation_gate(self) -> None:
        gpu = (ROOT / "src" / "skate3_native_scene_gpu.cpp").read_text(encoding="utf-8")
        self.assertIn(
            "REXCVAR_DECLARE(bool, skate3_native_render_scene_water_ssr);",
            gpu,
        )
        self.assertIn(
            "REXCVAR_GET(skate3_native_render_scene_water_ssr)",
            gpu,
        )
        self.assertRegex(
            gpu,
            r'!g_r\.ssr_failed\s*&&\s*\(ssr_glass_on\s*\|\|\s*ssr_water_on\)',
        )

    def test_water_only_path_does_not_capture_glass_or_ocean(self) -> None:
        gpu = (ROOT / "src" / "skate3_native_scene_gpu.cpp").read_text(encoding="utf-8")
        self.assertRegex(
            gpu,
            r'\(item\.water_flowing\s*&&\s*ssr_water_on\)',
        )
        self.assertRegex(
            gpu,
            r'\(item\.water\s*&&\s*ssr_glass_on\)',
        )
        self.assertNotRegex(
            gpu,
            r'\(item\.water\s*&&\s*\(ssr_glass_on\s*\|\|\s*ssr_water_on\)\)',
        )


if __name__ == "__main__":
    unittest.main()
