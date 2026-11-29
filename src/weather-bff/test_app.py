"""Unit tests for weather-bff pure logic (no network)."""

import unittest

from app import canonical_key, normalize_coords


class TestNormalize(unittest.TestCase):
    def test_rounds_to_4(self):
        out = normalize_coords({"latitude": "-34.60372", "longitude": "-58.38161"})
        self.assertEqual(out, {"latitude": "-34.6037", "longitude": "-58.3816"})

    def test_latlon_pair(self):
        out = normalize_coords({"lat": "52.52001", "lon": "13.40501"})
        self.assertEqual(out, {"lat": "52.52", "lon": "13.405"})

    def test_out_of_range(self):
        self.assertIsInstance(
            normalize_coords({"latitude": "91", "longitude": "0"}), str)

    def test_invalid_number(self):
        self.assertIsInstance(
            normalize_coords({"lat": "abc", "lon": "0"}), str)

    def test_count_clamped(self):
        out = normalize_coords({"name": "berlin", "count": "99"})
        self.assertEqual(out["count"], "10")

    def test_no_coords_passthrough(self):
        out = normalize_coords({"name": "oslo"})
        self.assertEqual(out, {"name": "oslo"})


class TestKey(unittest.TestCase):
    def test_stable_and_order_independent(self):
        a = canonical_key("forecast", {"latitude": "1", "longitude": "2"})
        b = canonical_key("forecast", {"longitude": "2", "latitude": "1"})
        self.assertEqual(a, b)
        self.assertEqual(len(a), 64)

    def test_endpoint_scoped(self):
        a = canonical_key("forecast", {"latitude": "1"})
        b = canonical_key("yr", {"latitude": "1"})
        self.assertNotEqual(a, b)


if __name__ == "__main__":
    unittest.main()
