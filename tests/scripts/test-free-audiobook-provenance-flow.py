#!/usr/bin/env python3
"""Offline provenance-flow regression for the free-audiobook writer."""
import ast, hashlib, json, os, subprocess, sys, tempfile, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
META = REPO / "scripts/free-audiobook-metadata.py"
IMPORT = REPO / "scripts/free-audiobook-import.py"
TRACKS = {"01 - Opening.mp3": b"opening-bytes", "02 - Closing.mp3": b"closing-bytes"}
CAPTURED = "2026-11-20T12:34:56Z"


class ProvenanceFlow(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="free-audiobook-flow-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.source = self.root / "source"
        self.source.mkdir()
        for name, payload in TRACKS.items():
            (self.source / name).write_bytes(payload)
        self.dest_root = self.root / "dest"
        self.dest_root.mkdir()
        self.before = {n: hashlib.sha256((self.source / n).read_bytes()).hexdigest() for n in TRACKS}

    def cli(self, script, *args):
        return subprocess.run([sys.executable, str(script), *map(str, args)],
                              cwd=str(REPO), capture_output=True, text=True, check=False)

    def test_provenance_reaches_sidecar_and_collision_is_fail_closed(self):
        item = {
            "metadata": {
                "identifier": "legendsjewsvol4_1705_librivox",
                "title": "The Legends of the Jews, Volume 4",
                "creator": "Louis Ginzberg", "language": "eng",
                "licenseurl": "http://creativecommons.org/publicdomain/mark/1.0/",
                "runtime": "13:16:23",
                "description": "Read in English by Ada White, and Bob Black.",
            },
            "files": [
                {"name": n, "format": "128Kbps MP3", "size": len(v)} for n, v in TRACKS.items()
            ] + [{"name": "a.torrent", "format": "Archive BitTorrent", "btih": "26e88899541a26f868b03cdc9e53f2e658559c30"}],
        }
        raw = (json.dumps(item, indent=2) + "\n").encode()
        item_path = self.root / "item.json"
        item_path.write_bytes(raw)
        meta = self.cli(META, "--input", item_path, "--captured-at", CAPTURED)
        self.assertEqual((meta.returncode, meta.stderr), (0, ""))
        record = json.loads(meta.stdout)
        self.assertEqual(record["source_sha256"], hashlib.sha256(raw).hexdigest())
        self.assertEqual(record["captured_at"], CAPTURED)
        self.assertEqual(record["narrators"], ["Ada White", "Bob Black"])
        self.assertEqual(item_path.read_bytes(), raw)
        rec = self.root / "record.json"
        rec.write_text(meta.stdout, encoding="utf-8")
        imp = self.cli(IMPORT, "--record", rec, "--source", self.source, "--dest-root", self.dest_root)
        self.assertEqual((imp.returncode, imp.stderr), (0, ""))
        dest, = list(self.dest_root.iterdir())
        for name, payload in TRACKS.items():
            src, dst = self.source / name, dest / name
            self.assertEqual((os.lstat(src).st_ino, os.lstat(src).st_dev),
                             (os.lstat(dst).st_ino, os.lstat(dst).st_dev))
            self.assertEqual(dst.read_bytes(), payload)
        side = json.loads((dest / ".free-audiobook-import.json").read_text())
        self.assertEqual(side["source_sha256"], record["source_sha256"])
        self.assertEqual(side["captured_at"], CAPTURED)
        self.assertEqual(side["imported_by"], "free-audiobook-import")
        self.assertEqual({n: hashlib.sha256((self.source / n).read_bytes()).hexdigest() for n in TRACKS}, self.before)
        snap = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in dest.iterdir() if p.is_file()}
        again = self.cli(IMPORT, "--record", rec, "--source", self.source, "--dest-root", self.dest_root)
        self.assertEqual(again.returncode, 1)
        self.assertEqual(again.stdout, "")
        self.assertIn("already exists", again.stderr)
        self.assertEqual({p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in dest.iterdir() if p.is_file()}, snap)
        self.assertEqual({n: hashlib.sha256((self.source / n).read_bytes()).hexdigest() for n in TRACKS}, self.before)

    def test_clis_are_stdlib_only_and_socket_free(self):
        forbidden = {"socket", "http", "urllib", "requests", "ftplib", "smtplib", "asyncio"}
        for script in (META, IMPORT):
            with self.subTest(script=script.name):
                tree = ast.parse(script.read_text(encoding="utf-8"))
                imported = set()
                for node in ast.walk(tree):
                    if isinstance(node, ast.Import):
                        imported.update(alias.name.split(".")[0] for alias in node.names)
                    elif isinstance(node, ast.ImportFrom) and node.module:
                        imported.add(node.module.split(".")[0])
                self.assertFalse(imported & forbidden,
                                 f"{script.name} imports network modules: {sorted(imported & forbidden)}")


if __name__ == "__main__":
    unittest.main()
