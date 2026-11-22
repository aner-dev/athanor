#!/usr/bin/env python3
"""Offline tests for scripts/podcast-transcribe.py (T3, S2-S4).

The Whisper module is a temporary fake; every fixture and output lives in a
system temp directory. No ABS call, credential or vault path is involved.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "scripts" / "podcast-transcribe.py"
WRAPPER = REPO / "mise" / "tasks" / "podcast" / "transcribe"

FAKE_WHISPER = textwrap.dedent(
    '''
    import json
    import os

    class _Info:
        duration = 10.0

    class _Segment:
        def __init__(self, start, end, text):
            self.start = start
            self.end = end
            self.text = text

    class WhisperModel:
        def __init__(self, model, *, device, compute_type):
            self._record(model=model, device=device, compute_type=compute_type)

        def transcribe(self, audio, *, language, beam_size):
            self._record(audio=audio, language=language, beam_size=beam_size)
            return iter([
                _Segment(0.0, 2.5, " Primer segmento "),
                _Segment(2.5, 5.0, "Segundo segmento"),
            ]), _Info()

        @staticmethod
        def _record(**event):
            with open(os.environ["FAKE_WHISPER_CALLS"], "a", encoding="utf-8") as handle:
                handle.write(json.dumps(event, sort_keys=True) + "\\n")
    '''
)


def frontmatter(text: str):
    lines = text.splitlines()
    assert lines and lines[0] == "---", text[:200]
    end = lines.index("---", 1)
    values = {}
    order = []
    for line in lines[1:end]:
        key, separator, value = line.partition(":")
        assert separator, line
        values[key.strip()] = value.strip()
        order.append(key.strip())
    return order, values


class PodcastTranscribeTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        (self.base / "fake_whisper.py").write_text(FAKE_WHISPER, encoding="utf-8")
        self.calls = self.base / "calls.jsonl"
        self.audio = self.base / "episode.mp3"
        self.audio.write_bytes(b"fake-audio")
        self.spec = self.base / "title.json"
        self.write_spec()
        self.out_md = self.base / "out" / "transcript.md"
        self.out_vtt = self.base / "out" / "transcript.vtt"
        self.out_md.parent.mkdir(parents=True)

    def write_spec(self, language="es", title="Cabala"):
        data = {
            "schema_version": 1,
            "library": "podcasts",
            "metadata": {"title": title, "language": language},
        }
        self.spec.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    def env(self):
        env = os.environ.copy()
        env["PYTHONPATH"] = str(self.base)
        env["FAKE_WHISPER_CALLS"] = str(self.calls)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        return env

    def events(self):
        if not self.calls.exists():
            return []
        return [json.loads(line) for line in self.calls.read_text(encoding="utf-8").splitlines()]

    def run_script(self, *extra, script=SCRIPT, spec=None, audio=None, env=None):
        if script == WRAPPER:
            command = [str(script)]
        else:
            command = [sys.executable, "-B", str(script)]
        command.extend(
            [
                "--spec", str(spec or self.spec),
                "--audio", str(audio or self.audio),
                "--out-md", str(self.out_md),
                *extra,
            ]
        )
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            env=env or self.env(),
            check=False,
        )

    def test_spanish_spec_produces_timestamped_markdown_with_fake_cpu_int8(self):
        result = self.run_script("--whisper-module", "fake_whisper")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"transcript: {self.out_md} language=es model=base segments=2\n",
        )

        order, values = frontmatter(self.out_md.read_text(encoding="utf-8"))
        self.assertEqual(
            order,
            ["status", "language", "transcript_model", "transcript_rtf", "dedup"],
        )
        self.assertEqual(values["status"], "draft-raw")
        self.assertEqual(values["language"], "es")
        self.assertEqual(values["transcript_model"], "faster-whisper/base cpu-int8")
        self.assertRegex(values["transcript_rtf"], r"^\d+\.\d{2}$")
        self.assertEqual(values["dedup"], "gap")

        body = self.out_md.read_text(encoding="utf-8").split("---\n\n", 1)[1]
        self.assertEqual(
            body,
            "[00:00:00] Primer segmento\n\n[00:00:02] Segundo segmento\n",
        )

        self.assertEqual(
            self.events(),
            [
                {"compute_type": "int8", "device": "cpu", "model": "base"},
                {"audio": str(self.audio), "beam_size": 5, "language": "es"},
            ],
        )

    def test_english_spec_is_not_forced_to_spanish_and_small_is_accepted(self):
        self.write_spec(language="en", title="English episode")
        result = self.run_script("--model", "small", "--whisper-module", "fake_whisper")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"transcript: {self.out_md} language=en model=small segments=2\n",
        )
        _, values = frontmatter(self.out_md.read_text(encoding="utf-8"))
        self.assertEqual(values["language"], "en")
        self.assertEqual(values["transcript_model"], "faster-whisper/small cpu-int8")
        self.assertEqual(self.events()[0]["model"], "small")
        self.assertEqual(self.events()[1]["language"], "en")

    def test_default_model_is_base_without_explicit_flag(self):
        result = self.run_script("--whisper-module", "fake_whisper")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.events()[0]["model"], "base")
        self.assertIn("model=base", result.stdout)

    def test_vtt_writer_emits_webvtt_when_requested(self):
        result = self.run_script("--whisper-module", "fake_whisper", "--out-vtt", str(self.out_vtt))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"transcript: {self.out_md} language=es model=base segments=2\n"
            f"vtt: {self.out_vtt}\n",
        )
        self.assertEqual(
            self.out_vtt.read_text(encoding="utf-8"),
            "WEBVTT\n\n"
            "00:00:00.000 --> 00:00:02.500\nPrimer segmento\n\n"
            "00:00:02.500 --> 00:00:05.000\nSegundo segmento\n",
        )

    def test_unsupported_language_is_rejected_without_touching_outputs(self):
        self.write_spec(language="fr")
        self.out_md.write_bytes(b"original-md\n")
        self.out_vtt.write_bytes(b"original-vtt\n")
        result = self.run_script("--whisper-module", "fake_whisper", "--out-vtt", str(self.out_vtt))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            "error: unsupported language 'fr' in spec (supported: es, en)\n",
        )
        self.assertEqual(self.out_md.read_bytes(), b"original-md\n")
        self.assertEqual(self.out_vtt.read_bytes(), b"original-vtt\n")
        self.assertEqual(self.events(), [])

    def test_unknown_model_is_rejected_without_creating_outputs(self):
        result = self.run_script("--model", "large", "--whisper-module", "fake_whisper")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            "error: unknown model 'large' (supported: base, small)\n",
        )
        self.assertFalse(self.out_md.exists())
        self.assertFalse(self.out_vtt.exists())
        self.assertEqual(self.events(), [])

    def test_missing_spec_and_audio_are_rejected_without_creating_outputs(self):
        missing_spec = self.base / "missing.json"
        result = self.run_script(
            "--whisper-module", "fake_whisper", spec=missing_spec
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: cannot read spec: {missing_spec}\n")

        missing_audio = self.base / "missing.mp3"
        result = self.run_script(
            "--whisper-module", "fake_whisper", audio=missing_audio
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: audio file not found: {missing_audio}\n")
        self.assertFalse(self.out_md.exists())
        self.assertFalse(self.out_vtt.exists())
        self.assertEqual(self.events(), [])

    def test_wrapper_forwards_arguments_without_credentials(self):
        result = self.run_script(
            "--whisper-module", "fake_whisper", script=WRAPPER
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            f"transcript: {self.out_md} language=es model=base segments=2\n",
        )
        self.assertEqual(self.events()[1]["language"], "es")

    def test_script_declares_no_vault_or_abs_surface(self):
        source = SCRIPT.read_text(encoding="utf-8")
        for forbidden in ("/home/aner/pkm", "ABS_API_KEY", "urllib.request", "requests."):
            self.assertNotIn(forbidden, source)
        self.assertNotIn("/home/aner/pkm", WRAPPER.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
