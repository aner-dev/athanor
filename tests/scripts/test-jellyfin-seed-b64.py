#!/usr/bin/env python3
"""Offline regression for the Jellyfin SSO-Auth plugin seed payload.

The render gate bundles every overlay into one YAML stream. A multi-thousand
line literal block in the seed ConfigMap makes kubeconform's error attribution
depend on bundle order, so the payload must stay on a single line. The decoded
bytes must remain the vendored ZIP.
"""

import base64
import hashlib
import io
import unittest
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SEED = REPO / "apps/media/jellyfin/base/provisioning/sso-auth_6.1.0.0.zip.b64"
EXPECTED_SHA256 = "6311d6b16e89a91e44ce9b5a32c09d28eda292a11b75cd6b942d7bc62664cd00"


class JellyfinSeedTests(unittest.TestCase):
    def test_seed_is_single_line_and_decodes_to_expected_zip(self):
        raw = SEED.read_bytes()
        self.assertEqual(raw.strip().count(b"\n"), 0,
                         "seed payload must be one base64 line, not a folded literal block")
        decoded = base64.b64decode(raw)
        self.assertEqual(hashlib.sha256(decoded).hexdigest(), EXPECTED_SHA256)
        with zipfile.ZipFile(io.BytesIO(decoded)) as archive:
            self.assertIsNone(archive.testzip(), "vendored ZIP failed its CRC check")

    def test_generator_key_matches_init_container_decode_path(self):
        kustomization = (REPO / "apps/media/jellyfin/base/kustomization.yaml").read_text()
        helm = (REPO / "apps/media/jellyfin/base/helm-release.yaml").read_text()
        self.assertIn("- provisioning/sso-auth_6.1.0.0.zip.b64", kustomization)
        self.assertIn('/seed/sso-auth_6.1.0.0.zip.b64', helm)
        self.assertIn("_b64.b64decode(", helm)
        self.assertNotIn("configmap-zip.yaml", helm)


if __name__ == "__main__":
    unittest.main()
