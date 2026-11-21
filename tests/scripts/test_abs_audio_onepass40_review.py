#!/usr/bin/env python3
"""Independent one-pass 40k review probes (S1-S5)."""

import json
import re
import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

REPO = Path(__file__).resolve().parents[2]

EXPECT = {
    "53-sutras-de-buda": ("2a71ee86-d43c-4115-8d73-a9839d1f8ea9", 15252453, 19065988),
    "como-alcanzar-el-conocimiento-de-los-mundos-superiores": (
        "c66e2478-f883-4a47-913b-97185203ed92", 430758956, 136086852),
    "hua-hu-ching": ("cf60082f-ed97-4bf3-8e5c-5536065326fe", 122644268, 39758266),
    "wen-tzu": ("b5391df5-d221-4183-91f7-1f7b903a91b8", 520709420, 166346507),
}


class OnePass40Review(unittest.TestCase):
    def test_default_and_ssot(self):
        script = (REPO / "scripts/abs-audio-optimize.py").read_text(encoding="utf-8")
        convention = (REPO / "docs/conventions/audio-optimization.md").read_text(encoding="utf-8")
        self.assertIn('"opus40"', script)
        self.assertIn('default="opus40"', script)
        self.assertIn("Presets (SSOT)", convention)
        self.assertIn("`opus40` (default)", convention)

    def test_specs(self):
        for name, (uid, before, after) in EXPECT.items():
            with self.subTest(spec=name):
                data = json.loads((REPO / "config/spoken-library/titles" / name
                                   / "title.json").read_text(encoding="utf-8"))
                self.assertTrue(all(p.endswith(".opus") for p in data["paths"]))
                self.assertEqual(data["abs_item_id"], uid)
                provenance = [x for x in data["provenance"] if x.get("preset") == "opus40"]
                self.assertEqual(len(provenance), 1)
                entry = provenance[0]
                self.assertTrue(entry["one_pass"])
                self.assertEqual((entry["before_bytes"], entry["after_bytes"]),
                                 (before, after))
                self.assertRegex(entry["output_sha256"], r"^[0-9a-f]{64}$")

    def test_tracker_evidence(self):
        text = (REPO / "odd/tasks/abs-audio-onepass40.md").read_text(encoding="utf-8")
        for needle in ["Errno 28", "yt-dlp -o - | ffmpeg -i pipe:0", "empty DELETE",
                       "26922.371313", "3714.967063", "7665.215396", "32544.293854",
                       "AMA Audiolibros", "0 updated"]:
            with self.subTest(needle=needle):
                self.assertIn(needle, text)


if __name__ == "__main__":
    unittest.main()
