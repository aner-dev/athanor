#!/usr/bin/env python3
"""Offline tests for scripts/spoken-source-lookup.py (T3, S1/S5-S7).

Every vault fixture lives in a fresh system temp directory. No live vault,
network endpoint, credential or repository config is read or written here.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "spoken-source-lookup.py"

SNAPSHOT = "anexos/fuentes-audio"
CAPTURE = "001 - captura"
ATOMIC = "200 - memoria/SILO - pkm"
ATOMIC_NESTED = "200 - memoria/SILO - sistemas/hilos"


def text_result(path: str, line: int, timestamp: str | None, rank: str,
                scope: str, excerpt: str) -> str:
    return f"{path}:{line}: [{timestamp or '-'}] [{rank}] [{scope}] {excerpt}"


class SpokenSourceLookupTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.vault = self.base / "vault"
        self.snapshot_dir = self.vault / SNAPSHOT
        self.capture_dir = self.vault / CAPTURE
        self.snapshot_dir.mkdir(parents=True)
        self.capture_dir.mkdir(parents=True)

    def write(self, relative: str, content: str | bytes) -> Path:
        path = self.vault / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            path.write_bytes(content)
        else:
            path.write_text(content, encoding="utf-8")
        return path

    def run_raw(self, *args: str, env_extra: dict[str, str] | None = None):
        env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}
        if env_extra:
            env.update(env_extra)
        return subprocess.run(
            [sys.executable, "-B", str(SCRIPT), *args],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )

    def run_lookup(self, *extra: str, query: str = "memoria",
                   vault: Path | None = None,
                   env_extra: dict[str, str] | None = None):
        return self.run_raw(
            "--vault", str(vault or self.vault),
            "--query", query,
            *extra,
            env_extra=env_extra,
        )

    def assert_success(self, result) -> None:
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stderr, "")

    def assert_text(self, result, *lines: str) -> None:
        self.assert_success(result)
        self.assertEqual(result.stdout, "results: " + str(len(lines)) + "\n"
                         + "".join(line + "\n" for line in lines))

    def install_network_blocker(self) -> dict[str, str]:
        blocker = self.base / "block-network"
        blocker.mkdir()
        (blocker / "sitecustomize.py").write_text(
            "import socket\n"
            "def blocked(*args, **kwargs):\n"
            "    raise RuntimeError('network is disabled for this test')\n"
            "socket.socket.connect = blocked\n"
            "socket.socket.connect_ex = blocked\n"
            "socket.create_connection = blocked\n"
            "socket.getaddrinfo = blocked\n",
            encoding="utf-8",
        )
        existing = os.environ.get("PYTHONPATH", "")
        prefix = str(blocker) + (os.pathsep + existing if existing else "")
        return {"PYTHONPATH": prefix}

    def vault_snapshot(self) -> tuple[list[str], dict[str, tuple[int, int, bytes]]]:
        directories = sorted(
            path.relative_to(self.vault).as_posix()
            for path in self.vault.rglob("*") if path.is_dir()
        )
        files = {
            path.relative_to(self.vault).as_posix(): (
                path.stat().st_mtime_ns, path.stat().st_size, path.read_bytes(),
            )
            for path in self.vault.rglob("*") if path.is_file()
        }
        return directories, files

    def test_bad_arguments_have_exact_stderr_and_no_stdout(self):
        missing = self.run_raw()
        self.assertEqual(missing.returncode, 2)
        self.assertEqual(missing.stdout, "")
        self.assertEqual(
            missing.stderr,
            "error: the following arguments are required: --vault, --query\n",
        )

        absent = self.base / "does-not-exist"
        result = self.run_lookup(vault=absent)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            f"error: vault directory not found: {absent}\n",
        )

        empty = self.run_lookup(query="   ")
        self.assertEqual(empty.returncode, 2)
        self.assertEqual(empty.stdout, "")
        self.assertEqual(empty.stderr, "error: query must not be empty\n")

        for extra, expected in (
            (("--scope", "bogus"),
             "error: argument --scope: invalid choice: 'bogus' "
             "(choose from 'snapshot', 'worksheet', 'capture', 'atomic', 'all')\n"),
            (("--format", "xml"),
             "error: argument --format: invalid choice: 'xml' "
             "(choose from 'text', 'json')\n"),
            (("--limit", "0"), "error: --limit must be a positive integer\n"),
            (("--limit", "-2"), "error: --limit must be a positive integer\n"),
            (("--limit", "many"), "error: --limit must be a positive integer\n"),
            (("--bogus",), "error: unrecognized arguments: --bogus\n"),
        ):
            with self.subTest(extra=extra):
                result = self.run_lookup(*extra)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
                self.assertEqual(result.stderr, expected)

    def test_timestamp_is_extracted_only_from_a_leading_marker(self):
        self.write(
            f"{SNAPSHOT}/qjz.md",
            "# Transcripción\n"
            "[00:00:42] memoria episódica y atención\n"
            "memoria en medio de la línea [00:01:00] no cuenta\n"
            "[0:01:00] memoria con marca inválida\n",
        )
        result = self.run_lookup(query="memoria")
        self.assert_text(
            result,
            text_result(f"{SNAPSHOT}/qjz.md", 2, "00:00:42", "exact", "snapshot",
                        "memoria episódica y atención"),
            text_result(f"{SNAPSHOT}/qjz.md", 3, None, "exact", "snapshot",
                        "memoria en medio de la línea [00:01:00] no cuenta"),
            text_result(f"{SNAPSHOT}/qjz.md", 4, None, "exact", "snapshot",
                        "[0:01:00] memoria con marca inválida"),
        )

    def test_atomic_notes_are_found_in_all_and_by_scope(self):
        self.write(
            f"{ATOMIC}/atencion.md",
            "---\nsource_id: qjz_07-DvE0\ntype: evergreen\n---\n"
            "memoria atómica de atención\n",
        )
        self.write(f"{ATOMIC_NESTED}/memoria.md", "memoria desde un SILO anidado\n")
        self.write(f"{SNAPSHOT}/raw.md", "memoria cruda\n")
        self.write(f"{CAPTURE}/nota.md", "memoria de captura\n")

        atomic_line = text_result(
            f"{ATOMIC}/atencion.md", 5, None, "exact", "atomic",
            "memoria atómica de atención",
        )
        nested_line = text_result(
            f"{ATOMIC_NESTED}/memoria.md", 1, None, "exact", "atomic",
            "memoria desde un SILO anidado",
        )
        capture_line = text_result(
            f"{CAPTURE}/nota.md", 1, None, "exact", "capture",
            "memoria de captura",
        )
        raw_line = text_result(
            f"{SNAPSHOT}/raw.md", 1, None, "exact", "snapshot", "memoria cruda",
        )
        self.assert_text(self.run_lookup("--scope", "atomic"), atomic_line, nested_line)
        self.assert_text(
            self.run_lookup("--scope", "all"),
            atomic_line, nested_line, capture_line, raw_line,
        )
        self.assert_text(
            self.run_lookup(), atomic_line, nested_line, capture_line, raw_line,
        )

    def test_ranking_is_exact_then_all_terms_then_any_term(self):
        self.write(f"{SNAPSHOT}/raw.md", "memoria atención en el habla\n")
        self.write(f"{CAPTURE}/nota.md", "memoria y atención compartidas\n")
        self.write(f"{CAPTURE}/snippet.md", "solo memoria aquí\n")
        result = self.run_lookup(query="memoria atención")
        self.assert_text(
            result,
            text_result(f"{SNAPSHOT}/raw.md", 1, None, "exact", "snapshot",
                        "memoria atención en el habla"),
            text_result(f"{CAPTURE}/nota.md", 1, None, "all", "capture",
                        "memoria y atención compartidas"),
            text_result(f"{CAPTURE}/snippet.md", 1, None, "any", "worksheet",
                        "solo memoria aquí"),
        )

    def test_score_ties_prefer_atomic_then_worksheet_then_curated_capture_then_capture_then_snapshot(self):
        self.write(f"{ATOMIC}/zz-atomica.md", "memoria aislada\n")
        self.write(f"{SNAPSHOT}/zz-raw.md", "memoria aislada\n")
        self.write(f"{SNAPSHOT}/aa-raw.md", "memoria aislada\n")
        self.write(f"{CAPTURE}/zz-nota.md", "memoria aislada\n")
        self.write(f"{CAPTURE}/aa-nota.md", "memoria aislada\n")
        self.write(
            f"{CAPTURE}/zz-curada.md",
            "---\nstatus: curated\n---\nmemoria aislada\n",
        )
        self.write(f"{CAPTURE}/zz-snippet.md", "memoria aislada\n")
        self.write(f"{CAPTURE}/aa-snippet.md", "memoria aislada\n")
        result = self.run_lookup()
        self.assert_text(
            result,
            text_result(f"{ATOMIC}/zz-atomica.md", 1, None, "exact", "atomic",
                        "memoria aislada"),
            text_result(f"{CAPTURE}/aa-snippet.md", 1, None, "exact", "worksheet",
                        "memoria aislada"),
            text_result(f"{CAPTURE}/zz-snippet.md", 1, None, "exact", "worksheet",
                        "memoria aislada"),
            text_result(f"{CAPTURE}/zz-curada.md", 4, None, "exact", "capture",
                        "memoria aislada"),
            text_result(f"{CAPTURE}/aa-nota.md", 1, None, "exact", "capture",
                        "memoria aislada"),
            text_result(f"{CAPTURE}/zz-nota.md", 1, None, "exact", "capture",
                        "memoria aislada"),
            text_result(f"{SNAPSHOT}/aa-raw.md", 1, None, "exact", "snapshot",
                        "memoria aislada"),
            text_result(f"{SNAPSHOT}/zz-raw.md", 1, None, "exact", "snapshot",
                        "memoria aislada"),
        )

    def test_scope_filtering_selects_only_the_named_surface(self):
        self.write(f"{ATOMIC}/atomica.md", "memoria atómica\n")
        self.write(f"{SNAPSHOT}/raw.md", "memoria cruda\n")
        self.write(f"{CAPTURE}/nota.md", "memoria de captura\n")
        self.write(f"{CAPTURE}/snippet.md", "memoria de worksheet\n")
        atomic_line = text_result(f"{ATOMIC}/atomica.md", 1, None, "exact", "atomic",
                                  "memoria atómica")
        raw_line = text_result(f"{SNAPSHOT}/raw.md", 1, None, "exact", "snapshot",
                               "memoria cruda")
        capture_line = text_result(f"{CAPTURE}/nota.md", 1, None, "exact", "capture",
                                   "memoria de captura")
        worksheet_line = text_result(f"{CAPTURE}/snippet.md", 1, None, "exact",
                                     "worksheet", "memoria de worksheet")
        expected = {
            "snapshot": (raw_line,),
            "capture": (capture_line,),
            "worksheet": (worksheet_line,),
            "atomic": (atomic_line,),
            "all": (atomic_line, worksheet_line, capture_line, raw_line),
        }
        for scope, lines in expected.items():
            with self.subTest(scope=scope):
                self.assert_text(self.run_lookup("--scope", scope), *lines)

    def test_limit_truncates_after_ranking(self):
        self.write(f"{SNAPSHOT}/raw.md", "memoria cruda\n")
        self.write(f"{CAPTURE}/nota.md", "memoria de captura\n")
        self.write(f"{CAPTURE}/snippet.md", "memoria de worksheet\n")
        self.assert_text(
            self.run_lookup("--limit", "1"),
            text_result(f"{CAPTURE}/snippet.md", 1, None, "exact", "worksheet",
                        "memoria de worksheet"),
        )

    def test_source_id_filter_reads_manifest_and_frontmatter(self):
        self.write(
            f"{SNAPSHOT}/manifest.jsonl",
            '{"source_id":"qjz_07-DvE0","relpath":"qjz_07-DvE0.md"}\n'
            '{"source_id":"otro","relpath":"otro.md"}\n',
        )
        self.write(f"{SNAPSHOT}/qjz_07-DvE0.md", "memoria de qjz\n")
        self.write(f"{SNAPSHOT}/otro.md", "memoria ajena\n")
        self.write(
            f"{CAPTURE}/snippet-qjz.md",
            "---\nsource_id: qjz_07-DvE0\n---\nmemoria curada\n",
        )
        self.write(
            f"{CAPTURE}/nota-otra.md",
            "---\nid: canal:otra\n---\nmemoria de otra\n",
        )
        self.write(
            f"{ATOMIC}/atomica-qjz.md",
            "---\nsource_id: qjz_07-DvE0\n---\nmemoria atómica curada\n",
        )
        self.write(
            f"{ATOMIC}/atomica-otra.md",
            "---\nsource_id: otra\n---\nmemoria atómica ajena\n",
        )
        self.write(
            f"{ATOMIC}/qjz_07-DvE0.md",
            "---\nsource_id: distinta\n---\nmemoria atómica mal etiquetada\n",
        )

        self.assert_text(
            self.run_lookup("--source-id", "qjz_07-DvE0"),
            text_result(f"{ATOMIC}/atomica-qjz.md", 4, None, "exact", "atomic",
                        "memoria atómica curada"),
            text_result(f"{CAPTURE}/snippet-qjz.md", 4, None, "exact", "worksheet",
                        "memoria curada"),
            text_result(f"{SNAPSHOT}/qjz_07-DvE0.md", 1, None, "exact", "snapshot",
                        "memoria de qjz"),
        )
        self.assert_text(
            self.run_lookup("--source-id", "canal:otra"),
            text_result(f"{CAPTURE}/nota-otra.md", 4, None, "exact", "capture",
                        "memoria de otra"),
        )
        self.assert_text(
            self.run_lookup("--scope", "atomic", "--source-id", "otra"),
            text_result(f"{ATOMIC}/atomica-otra.md", 4, None, "exact", "atomic",
                        "memoria atómica ajena"),
        )
        self.assert_text(self.run_lookup("--source-id", "desconocido"))

    def test_curator_manifest_keys_are_honored_for_source_id(self):
        self.write(f"{SNAPSHOT}/artifact.md", "memoria sin id propio\n")
        self.write(
            f"{SNAPSHOT}/manifest.jsonl",
            '{"source_id":"podcast:probe","snapshot":"anexos/fuentes-audio/artifact.md"}\n',
        )
        result = self.run_lookup("--source-id", "podcast:probe", query="memoria sin id")
        self.assert_text(
            result,
            text_result(f"{SNAPSHOT}/artifact.md", 1, None, "exact", "snapshot",
                        "memoria sin id propio"),
        )

    def test_curator_worksheet_and_capture_keys_are_honored_for_source_id(self):
        self.write(f"{SNAPSHOT}/probe.worksheet.md", "memoria en worksheet\n")
        self.write(f"{CAPTURE}/probe-capture.md", "memoria en captura\n")
        self.write(
            f"{SNAPSHOT}/manifest.jsonl",
            '{"source_id":"podcast:probe",'
            '"worksheet":"anexos/fuentes-audio/probe.worksheet.md",'
            '"capture":"001 - captura/probe-capture.md"}\n',
        )
        worksheet_line = text_result(
            f"{SNAPSHOT}/probe.worksheet.md", 1, None, "exact", "worksheet",
            "memoria en worksheet",
        )
        capture_line = text_result(
            f"{CAPTURE}/probe-capture.md", 1, None, "exact", "capture",
            "memoria en captura",
        )
        self.assert_text(self.run_lookup("--source-id", "podcast:probe"),
                         worksheet_line, capture_line)
        self.assert_text(
            self.run_lookup("--scope", "worksheet", "--source-id", "podcast:probe"),
            worksheet_line,
        )
        self.assert_text(
            self.run_lookup("--scope", "capture", "--source-id", "podcast:probe"),
            capture_line,
        )

    def test_json_contract_and_limit(self):
        self.write(f"{SNAPSHOT}/raw.md", "memoria cruda\n")
        self.write(f"{CAPTURE}/nota.md", "memoria capturada\n")
        self.write(f"{CAPTURE}/snippet.md", "memoria curada\n")
        result = self.run_lookup("--format", "json", "--limit", "2")
        self.assert_success(result)
        expected = {
            "query": "memoria",
            "scope": "all",
            "source_id": None,
            "limit": 2,
            "count": 2,
            "results": [
                {
                    "path": f"{CAPTURE}/snippet.md",
                    "line": 1,
                    "timestamp": None,
                    "rank": "exact",
                    "scope": "worksheet",
                    "excerpt": "memoria curada",
                },
                {
                    "path": f"{CAPTURE}/nota.md",
                    "line": 1,
                    "timestamp": None,
                    "rank": "exact",
                    "scope": "capture",
                    "excerpt": "memoria capturada",
                },
            ],
        }
        self.assertEqual(
            result.stdout,
            json.dumps(expected, ensure_ascii=False, indent=2) + "\n",
        )

    def test_exclusions_read_only_and_no_network(self):
        self.write(f"{ATOMIC}/permitida.md", "memoria atómica permitida\n")
        self.write(f"{SNAPSHOT}/raw.md", "memoria permitida\n")
        self.write(f"{CAPTURE}/nota.md", "memoria de captura\n")
        self.write(f"{ATOMIC}/pkm-privado/secret.md", "memoria privada\n")
        self.write("200 - memoria/otro/fuera.md", "memoria fuera de silo\n")
        link_target = self.write("enlace.md", "memoria enlace\n")
        (self.vault / ATOMIC / "link.md").symlink_to(link_target)
        self.write(f"{ATOMIC}/.git/decoy.md", "memoria git\n")
        self.write(f"{ATOMIC}/.obsidian/decoy.md", "memoria obsidian\n")
        self.write(f"{ATOMIC}/binario.bin", b"memoria binario\x00de prueba\n")
        self.write(f"{ATOMIC}/huge.md",
                   "memoria gigante\n" + "x" * (5 * 1024 * 1024))
        self.write(f"{ATOMIC}/manifest.jsonl", '{"text":"memoria manifest"}\n')

        before_dirs, before_files = self.vault_snapshot()
        result = self.run_lookup("--format", "json",
                                 env_extra=self.install_network_blocker())
        self.assert_success(result)
        payload = json.loads(result.stdout)
        self.assertEqual([item["path"] for item in payload["results"]], [
            f"{ATOMIC}/permitida.md",
            f"{CAPTURE}/nota.md",
            f"{SNAPSHOT}/raw.md",
        ])
        for forbidden in ("privada", "fuera de silo", "enlace", "git", "obsidian",
                          "binario", "gigante", "manifest"):
            self.assertNotIn(forbidden, result.stdout)
        self.assertEqual(before_dirs, self.vault_snapshot()[0])
        self.assertEqual(before_files, self.vault_snapshot()[1])


if __name__ == "__main__":
    unittest.main()
