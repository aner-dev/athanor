#!/usr/bin/env python3
"""Static contract for the typed A→B map routing UI.

The viewer is a ConfigMap with embedded HTML/JS and has no JS unit-test harness.
This test checks the public DOM contract and the request shape that the browser
must send to the existing geocoder and Valhalla services.
"""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
VIEWER = ROOT / "apps" / "tiles" / "base" / "networking" / "viewer-config.yaml"


class TypedABViewerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = VIEWER.read_text(encoding="utf-8")

    def test_separate_typed_address_inputs_exist(self):
        self.assertIn('id="route-origin"', self.text)
        self.assertIn('id="route-destination"', self.text)
        self.assertRegex(
            self.text,
            r'<input[^>]+id="route-origin"[^>]+type="search"',
        )
        self.assertRegex(
            self.text,
            r'<input[^>]+id="route-destination"[^>]+type="search"',
        )

    def test_shortest_and_fast_modes_exist(self):
        self.assertIn('id="route-mode"', self.text)
        self.assertIn('value="fast"', self.text)
        self.assertIn('value="shortest"', self.text)

    def test_typed_addresses_are_geocoded(self):
        self.assertIn('function geocodeAddress', self.text)
        self.assertIn('new URL("/search", GEOCODE)', self.text)

    def test_route_payload_supports_shortest_mode(self):
        self.assertIn('costing_options', self.text)
        self.assertIn('shortest:', self.text)
        self.assertIn('disable_hierarchy_pruning', self.text)

    def test_click_based_route_selection_is_removed(self):
        self.assertNotIn('if (!armed) return;', self.text)
        self.assertNotIn('elegí el origen', self.text)


if __name__ == "__main__":
    unittest.main()
