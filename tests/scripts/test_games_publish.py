"""Regresiones del publicador de juegos (T5, S1/S3/S6).

Sin cluster, sin red y sin secretos: cada caso apunta el publicador a un par de
directorios temporales con GAMES_PUBLISH_STAGING / GAMES_PUBLISH_DATA. El quinto
caso es estructural y comprueba que el wiring siga siendo el de un writer
único, sin superficie de red.
"""

from __future__ import annotations

import ast
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "apps" / "media" / "games" / "base" / "publish.py"
README = REPO_ROOT / "apps" / "media" / "games" / "base" / "README.md"
CRONJOB = REPO_ROOT / "apps" / "media" / "games" / "base" / "cronjob-publish.yaml"

EXIT_OK = 0
EXIT_MISSING = 3
EXIT_MANIFEST = 8
EXIT_UNVERIFIED = 9
EXIT_CONFLICT = 10


class GamesPublishTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="games-publish-test-")
        self.root = pathlib.Path(self._tmp.name)
        self.staging = self.root / "staging"
        self.data = self.root / "data"
        self.incoming = self.staging / "incoming"
        self.verified = self.staging / "verified" / "psx"
        self.incoming.mkdir(parents=True)
        self.verified.mkdir(parents=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    @staticmethod
    def _sha(payload: bytes) -> str:
        return hashlib.sha256(payload).hexdigest()

    def _stage(self, name: str, payload: bytes) -> pathlib.Path:
        path = self.verified / name
        path.write_bytes(payload)
        return path

    @staticmethod
    def _record(name: str, payload: bytes, platform: str = "psx", **extra: object) -> dict:
        record = {
            "platform": platform,
            "file": name,
            "size": len(payload),
            "sha256": GamesPublishTest._sha(payload),
            "verification": "VERIFIED",
        }
        record.update(extra)
        return record

    def _manifest(self, *records: dict) -> pathlib.Path:
        path = self.incoming / "manifest.jsonl"
        path.write_text(
            "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
            encoding="utf-8",
        )
        return path

    def _run(self, *args: str) -> subprocess.CompletedProcess[str]:
        env = dict(
            os.environ,
            GAMES_PUBLISH_STAGING=str(self.staging),
            GAMES_PUBLISH_DATA=str(self.data),
        )
        return subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            env=env,
            text=True,
            capture_output=True,
            check=False,
        )

    def _dest(self, name: str) -> pathlib.Path:
        return self.data / "media" / "games" / "psx" / name

    def test_01_verified_gate_and_hash_recheck(self) -> None:
        payload = b"cue-verified"
        self._stage("Game.cue", payload)
        self._manifest(self._record("Game.cue", payload, verification="UNVERIFIED"))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_UNVERIFIED, result.stderr)
        self.assertFalse(self._dest("Game.cue").exists(), "UNVERIFIED publicó bytes")

        self._manifest(self._record("Game.cue", payload))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_OK, result.stderr)
        self.assertEqual(self._dest("Game.cue").read_bytes(), payload)

        self._stage("Game.cue", b"tampered-after-manifest")
        result = self._run()
        self.assertEqual(result.returncode, EXIT_MANIFEST, result.stderr)
        self.assertEqual(
            self._dest("Game.cue").read_bytes(),
            payload,
            "un hash divergente sobrescribió la biblioteca",
        )

        # Un manifiesto AUSENTE es exit 3, no 8; la documentación debe decirlo.
        (self.incoming / "manifest.jsonl").unlink()
        result = self._run()
        self.assertEqual(result.returncode, EXIT_MISSING, result.stderr)
        for doc in (SCRIPT, README):
            flat = " ".join(doc.read_text(encoding="utf-8").replace("`", "").split())
            self.assertIn("3 staging o manifiesto ausente", flat, f"{doc} no documenta exit 3")
            self.assertIn("8 manifiesto inconsistente", flat, f"{doc} no documenta exit 8")
            self.assertNotIn("8 manifiesto ausente", flat, f"{doc} repite el desajuste")

    def test_02_idempotent_skip_and_conflict_no_overwrite(self) -> None:
        first = b"published-bytes"
        self._stage("Game.bin", first)
        self._manifest(self._record("Game.bin", first))
        self.assertEqual(self._run().returncode, EXIT_OK)

        destination = self._dest("Game.bin")
        before = (destination.stat().st_ino, destination.stat().st_mtime_ns)
        result = self._run()
        self.assertEqual(result.returncode, EXIT_OK, result.stderr)
        self.assertIn("skip", result.stdout.lower())
        self.assertEqual((destination.stat().st_ino, destination.stat().st_mtime_ns), before)

        replacement = b"different-verified-bytes"
        self._stage("Game.bin", replacement)
        self._manifest(self._record("Game.bin", replacement))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_CONFLICT, result.stderr)
        self.assertEqual(destination.read_bytes(), first, "el conflicto sobrescribió el destino")
        self.assertEqual(list(destination.parent.glob(".*games-publish*.tmp")), [])

    def test_03_traversal_and_symlink_fail_closed(self) -> None:
        self._manifest(self._record("x.bin", b"x", platform="../escape"))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_MANIFEST, result.stderr)
        self.assertFalse((self.root / "escape").exists())

        self._manifest(self._record("../outside.bin", b"x"))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_MANIFEST, result.stderr)

        outside = self.root / "outside-target.bin"
        outside.write_bytes(b"bytes fuera de staging")
        link = self.verified / "Link.bin"
        link.symlink_to(outside)
        self._manifest(self._record("Link.bin", outside.read_bytes()))
        result = self._run()
        self.assertEqual(result.returncode, EXIT_MANIFEST, result.stderr)
        self.assertIn("sale de", result.stderr)
        self.assertFalse(self._dest("Link.bin").exists())
        self.assertEqual(outside.read_bytes(), b"bytes fuera de staging")

    def test_04_derived_chd_with_generic_verifier_ref(self) -> None:
        chd = b"chd-container-bytes"
        self._stage("Game.chd", chd)
        firmware = b"not-media-bios"
        self._stage("bios.bin", firmware)
        self._manifest(
            self._record("Game.chd", chd, verifier_ref="chdman-verify/0.275"),
            self._record("bios.bin", firmware, kind="firmware"),
        )
        result = self._run()
        self.assertEqual(result.returncode, EXIT_OK, result.stderr)
        self.assertEqual(self._dest("Game.chd").read_bytes(), chd)
        self.assertIn("verifier_ref=chdman-verify/0.275", result.stdout)
        self.assertFalse(self._dest("bios.bin").exists(), "firmware entró en media/games")

    def test_05_no_network_and_single_writer_structure(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")
        modules: set[str] = set()
        for node in ast.walk(ast.parse(source)):
            if isinstance(node, ast.Import):
                modules.update(alias.name.split(".")[0] for alias in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                modules.add(node.module.split(".")[0])
        self.assertFalse(
            modules & {"urllib", "http", "requests", "socket", "subprocess", "kubernetes"},
            f"el publicador importa superficie de red/API: {sorted(modules)}",
        )
        self.assertNotIn("kubectl", source)

        cronjob = CRONJOB.read_text(encoding="utf-8")
        for expected in (
            'schedule: "0 0 31 2 *"',
            "suspend: true",
            "claimName: qbittorrent-data",
            "hostPath:",
            "readOnly: true",
            "automountServiceAccountToken: false",
            "enableServiceLinks: false",
            'drop: ["ALL"]',
            "readOnlyRootFilesystem: true",
        ):
            self.assertIn(expected, cronjob, f"falta el invariante {expected!r}")
        self.assertIsNone(re.search(r"(?m)^\s*subPath:", cronjob), "el writer usa subPath")
        self.assertNotIn("kind: Service", cronjob)
        self.assertNotIn("HTTP_PROXY", cronjob)


if __name__ == "__main__":
    unittest.main()
