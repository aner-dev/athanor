#!/usr/bin/env python3
"""Offline tests for the local-first YouTube → text → PKM Markdown lane.

Every executable, fixture, cache and note destination is a system-temp fake:
no socket, credential, ABS call, download or live-vault write is involved.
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
SCRIPT = REPO / "scripts" / "youtube-to-pkm-transcript.py"
WRAPPER = REPO / "mise" / "tasks" / "youtube" / "transcribe"

URL = "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
VIDEO_ID = "dQw4w9WgXcQ"
TITLE = "Charla sobre Kafka"
NOTE_NAME = "youtube-dqw4w9wgxcq-charla-sobre-kafka.md"

FAKE_DOWNLOADER = textwrap.dedent(
    '''
    import json
    import os
    import sys
    from pathlib import Path

    args = sys.argv[1:]

    def record(kind):
        with open(os.environ["FAKE_CALLS"], "a", encoding="utf-8") as handle:
            handle.write(json.dumps(
                {"tool": "downloader", "kind": kind, "args": args}, sort_keys=True
            ) + "\\n")

    if "--dump-single-json" in args:
        record("metadata")
        metadata = {
            "id": os.environ.get("FAKE_VIDEO_ID", "dQw4w9WgXcQ"),
            "title": os.environ.get("FAKE_TITLE", "Charla sobre Kafka"),
        }
        language = os.environ.get("FAKE_LANGUAGE", "")
        if language:
            metadata["language"] = language
        print(json.dumps(metadata, ensure_ascii=False))
    elif os.environ.get("FAKE_SKIP_AUDIO") == "1":
        record("audio")
    else:
        template = args[args.index("-o") + 1]
        extension = os.environ.get("FAKE_AUDIO_EXT", "webm")
        target = Path(template.replace("%(ext)s", extension))
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(b"fake-audio")
        record("audio")
    '''
)

FAKE_TRANSCRIBER = textwrap.dedent(
    '''
    import json
    import os
    import sys
    from pathlib import Path

    args = sys.argv[1:]

    def value(flag):
        return args[args.index(flag) + 1]

    spec_path = Path(value("--spec"))
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    metadata = spec["metadata"]
    with open(os.environ["FAKE_CALLS"], "a", encoding="utf-8") as handle:
        handle.write(json.dumps({
            "tool": "transcriber",
            "args": args,
            "spec_language": metadata["language"],
            "spec_id": spec["identity"]["p0"],
            "spec_title": metadata["title"],
            "spec_source_url": metadata["source_url"],
            "spec_path": str(spec_path),
        }, sort_keys=True) + "\\n")

    audio = Path(value("--audio"))
    if not audio.is_file():
        print(f"audio missing: {audio}", file=sys.stderr)
        sys.exit(1)
    out = Path(value("--out-md"))
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(
        "---\\nstatus: draft-raw\\nlanguage: " + metadata["language"] + "\\n---\\n\\n"
        "[00:00:00] Texto de prueba\\n",
        encoding="utf-8",
    )
    print(f"transcript: {out} language={metadata['language']} segments=1")
    '''
)

FAKE_NOTE_WRITER = textwrap.dedent(
    '''
    import json
    import os
    import re
    import sys
    import unicodedata
    from pathlib import Path

    args = sys.argv[1:]

    def value(flag):
        return args[args.index(flag) + 1]

    def slugify(title):
        normalized = unicodedata.normalize("NFKD", title)
        ascii_title = "".join(
            char for char in normalized if not unicodedata.combining(char)
        ).encode("ascii", "ignore").decode("ascii")
        return re.sub(r"[^a-z0-9]+", "-", ascii_title.lower()).strip("-")

    spec_path = Path(value("--spec"))
    title = json.loads(spec_path.read_text(encoding="utf-8"))["metadata"]["title"]
    out_dir = Path(value("--out-dir"))
    target = out_dir / (slugify(title) + ".md")

    with open(os.environ["FAKE_CALLS"], "a", encoding="utf-8") as handle:
        handle.write(json.dumps(
            {"tool": "note-writer", "args": args, "target": str(target)}, sort_keys=True
        ) + "\\n")

    if "--apply" not in args:
        print(f"note (dry-run): {target}")
        sys.exit(0)
    if target.exists():
        print(f"error: note already exists: {target}", file=sys.stderr)
        sys.exit(4)
    target.write_text(
        "# " + title + "\\n\\n" + Path(value("--transcript")).read_text(encoding="utf-8"),
        encoding="utf-8",
    )
    print(f"note: {target}")
    '''
)


def compact_json(payload: dict) -> str:
    return json.dumps(payload, sort_keys=True, separators=(",", ":")) + "\n"


class YoutubeToPkmTranscriptTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.cache = self.base / "cache"
        self.out_dir = self.base / "vault"
        self.cache.mkdir()
        self.out_dir.mkdir()
        self.calls = self.base / "calls.jsonl"
        fakes = self.base / "fakes"
        fakes.mkdir()
        self.downloader = fakes / "fake_downloader.py"
        self.transcriber = fakes / "fake_transcriber.py"
        self.note_writer = fakes / "fake_note_writer.py"
        self.downloader.write_text(FAKE_DOWNLOADER, encoding="utf-8")
        self.transcriber.write_text(FAKE_TRANSCRIBER, encoding="utf-8")
        self.note_writer.write_text(FAKE_NOTE_WRITER, encoding="utf-8")

    def env(self, **overrides):
        env = os.environ.copy()
        env.update(
            {
                "FAKE_CALLS": str(self.calls),
                "FAKE_VIDEO_ID": VIDEO_ID,
                "FAKE_TITLE": TITLE,
                "PYTHONDONTWRITEBYTECODE": "1",
            }
        )
        env.update(overrides)
        return env

    def run_cli(self, *args, wrapper=False, env=None):
        command = (
            [str(WRAPPER)]
            if wrapper
            else [sys.executable, "-B", str(SCRIPT)]
        )
        command.extend(args)
        return subprocess.run(
            command,
            capture_output=True,
            text=True,
            env=env or self.env(),
            check=False,
        )

    def preview_args(self, mode, *, url=URL, out_dir=None, cache=None, language=None, **flags):
        args = [
            mode,
            "--url",
            url,
            "--out-dir",
            str(out_dir or self.out_dir),
            "--cache-dir",
            str(cache or self.cache),
        ]
        if language is not None:
            args.extend(["--language", language])
        for flag, value in flags.items():
            option = flag if flag.startswith("--") else "--" + flag.replace("_", "-")
            text = str(value)
            if text.startswith("-"):
                args.append(f"{option}={text}")
            else:
                args.extend([option, text])
        return args

    def apply_args(self, *, url=URL, language=None, out_dir=None, cache=None, **overrides):
        executables = {
            "downloader": self.downloader,
            "transcriber": self.transcriber,
            "note_writer": self.note_writer,
        }
        executables.update(overrides)
        args = self.preview_args(
            "--apply",
            url=url,
            out_dir=out_dir,
            cache=cache,
            **{
                name if name.startswith("--") else "--" + name.replace("_", "-"): value
                for name, value in executables.items()
            },
        )
        if language is not None:
            args.extend(["--language", language])
        return args

    def expected_preview(self, mode, *, language="auto", url=URL, video_id=VIDEO_ID,
                         out_dir=None, cache=None):
        mode_label = mode[2:] if mode.startswith("--") else mode
        return compact_json(
            {
                "cache_dir": str(cache or self.cache),
                "language": language,
                "mode": mode_label,
                "out_dir": str(out_dir or self.out_dir),
                "url": url,
                "video_id": video_id,
            }
        )

    def expected_apply(self, *, language="es", out_dir=None, cache=None,
                       note_name=NOTE_NAME, audio_name=None):
        cache_dir = cache or self.cache
        return compact_json(
            {
                "audio": str(cache_dir / (audio_name or VIDEO_ID + ".webm")),
                "language": language,
                "note": str((out_dir or self.out_dir) / note_name),
                "status": "applied",
                "transcript": str(cache_dir / (VIDEO_ID + ".md")),
                "video_id": VIDEO_ID,
            }
        )

    def fresh_case(self, label):
        case_dir = self.base / label
        case_dir.mkdir()
        cache = case_dir / "cache"
        out = case_dir / "vault"
        cache.mkdir()
        out.mkdir()
        return case_dir, cache, out

    def events(self, path=None):
        source = path or self.calls
        if not source.exists():
            return []
        return [json.loads(line) for line in source.read_text(encoding="utf-8").splitlines()]

    def event_shape(self):
        return [(event["tool"], event.get("kind")) for event in self.events()]

    def test_check_is_socket_free_and_prints_exact_preview_contract(self):
        missing = self.base / "does-not-exist"
        result = self.run_cli(
            *self.preview_args("--check", downloader=missing, transcriber=missing, note_writer=missing)
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_preview("--check"))
        self.assertFalse(self.calls.exists())
        self.assertFalse((self.cache / (VIDEO_ID + ".webm")).exists())
        self.assertEqual(list(self.out_dir.iterdir()), [])

    def test_dry_run_is_socket_free_and_honors_language_override(self):
        result = self.run_cli(*self.preview_args("--dry-run", language="en"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_preview("--dry-run", language="en"))
        self.assertFalse(self.calls.exists())

    def test_valid_url_forms_parse_the_video_id_without_network(self):
        for url in (
            f"https://youtu.be/{VIDEO_ID}?t=12",
            f"https://www.youtube.com/shorts/{VIDEO_ID}",
            f"https://m.youtube.com/watch?v={VIDEO_ID}&feature=share",
        ):
            with self.subTest(url=url):
                result = self.run_cli(*self.preview_args("--check", url=url))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(
                    result.stdout, self.expected_preview("--check", url=url)
                )
        self.assertFalse(self.calls.exists())

    def test_invalid_youtube_urls_are_rejected(self):
        for url in (
            "https://example.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=short",
            "https://www.youtube.com/playlist?list=PL1234567890",
            "not-a-url",
        ):
            with self.subTest(url=url):
                result = self.run_cli(*self.preview_args("--check", url=url))
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
                self.assertEqual(
                    result.stderr, f"error: invalid YouTube URL: {url}\n"
                )
        self.assertFalse(self.calls.exists())

    def test_unsupported_language_and_bad_dirs_are_rejected(self):
        result = self.run_cli(*self.preview_args("--check", language="fr"))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr, "error: unsupported language 'fr' (supported: auto, es, en)\n"
        )

        missing_out = self.base / "missing-vault"
        result = self.run_cli(*self.preview_args("--check", out_dir=missing_out))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr, f"error: output directory does not exist: {missing_out}\n"
        )

        missing_cache = self.base / "missing-cache"
        result = self.run_cli(*self.preview_args("--check", cache=missing_cache))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr, f"error: cache directory does not exist: {missing_cache}\n"
        )
        self.assertFalse(self.calls.exists())

    def test_apply_with_fakes_succeeds_in_order_and_writes_one_note(self):
        result = self.run_cli(*self.apply_args(language="es"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_apply())

        self.assertEqual(
            self.event_shape(),
            [
                ("downloader", "metadata"),
                ("downloader", "audio"),
                ("transcriber", None),
                ("note-writer", None),
            ],
        )
        metadata_call, audio_call, transcribe_call, note_call = self.events()
        self.assertEqual(
            metadata_call["args"],
            ["--dump-single-json", "--skip-download", "--no-playlist", URL],
        )
        self.assertEqual(
            audio_call["args"],
            [
                "-f", "bestaudio/best", "--no-playlist",
                "-o", str(self.cache / (VIDEO_ID + ".%(ext)s")), URL,
            ],
        )
        for reencode_flag in ("--extract-audio", "--audio-format", "opus"):
            self.assertNotIn(reencode_flag, audio_call["args"])
        self.assertEqual(
            transcribe_call["args"][:2], ["--spec", transcribe_call["args"][1]]
        )
        self.assertEqual(transcribe_call["spec_language"], "es")
        self.assertEqual(transcribe_call["spec_id"], f"youtube:{VIDEO_ID}")
        self.assertEqual(transcribe_call["spec_title"], f"[YouTube {VIDEO_ID}] {TITLE}")
        self.assertEqual(transcribe_call["spec_source_url"], URL)
        self.assertFalse(Path(transcribe_call["spec_path"]).exists())
        self.assertEqual(note_call["args"][-1], "--apply")
        self.assertEqual(note_call["target"], str(self.out_dir / NOTE_NAME))

        self.assertEqual((self.cache / (VIDEO_ID + ".webm")).read_bytes(), b"fake-audio")
        self.assertIn("[00:00:00] Texto de prueba", (self.cache / (VIDEO_ID + ".md")).read_text(encoding="utf-8"))
        self.assertEqual([path.name for path in self.out_dir.iterdir()], [NOTE_NAME])
        self.assertIn(f"# [YouTube {VIDEO_ID}] {TITLE}", (self.out_dir / NOTE_NAME).read_text(encoding="utf-8"))

    def test_auto_language_uses_metadata_and_fails_closed_without_supported_hint(self):
        result = self.run_cli(*self.apply_args(), env=self.env(FAKE_LANGUAGE="en"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, self.expected_apply(language="en"))
        self.assertEqual(self.events()[2]["spec_language"], "en")

        second_out = self.base / "vault-auto-no-language"
        second_out.mkdir()
        second_cache = self.base / "cache-auto-no-language"
        second_cache.mkdir()
        second_calls = self.base / "calls-no-language.jsonl"
        env = self.env()
        env["FAKE_CALLS"] = str(second_calls)
        env.pop("FAKE_LANGUAGE", None)
        result = self.run_cli(
            *self.apply_args(out_dir=second_out, cache=second_cache), env=env
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            "error: cannot infer language from metadata; pass --language es|en\n",
        )
        events = [
            json.loads(line) for line in second_calls.read_text(encoding="utf-8").splitlines()
        ]
        self.assertEqual([event["tool"] for event in events], ["downloader"])
        self.assertEqual(list(second_out.iterdir()), [])
        self.assertEqual(list(second_cache.iterdir()), [])

    def test_explicit_language_override_beats_metadata_language(self):
        result = self.run_cli(
            *self.apply_args(language="en"), env=self.env(FAKE_LANGUAGE="es")
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, self.expected_apply(language="en"))
        self.assertEqual(self.events()[2]["spec_language"], "en")

    def test_existing_target_note_is_rejected_before_any_download(self):
        target = self.out_dir / NOTE_NAME
        target.write_bytes(b"human-owned\n")
        result = self.run_cli(*self.apply_args())
        self.assertEqual(result.returncode, 4)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, f"error: note already exists: {target}\n")
        self.assertEqual(target.read_bytes(), b"human-owned\n")
        self.assertFalse(self.calls.exists())
        self.assertFalse((self.cache / (VIDEO_ID + ".webm")).exists())

    def test_missing_audio_after_download_is_rejected_without_transcribing(self):
        result = self.run_cli(
            *self.apply_args(language="es"), env=self.env(FAKE_SKIP_AUDIO="1")
        )
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            f"error: audio file not found: {self.cache / (VIDEO_ID + '.*')}\n",
        )
        self.assertEqual(
            self.event_shape(),
            [("downloader", "metadata"), ("downloader", "audio")],
        )

    def test_missing_executables_are_rejected_before_any_call(self):
        missing = self.base / "no-such-downloader"
        result = self.run_cli(*self.apply_args(downloader=missing))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr, f"error: downloader executable not found: {missing}\n"
        )
        self.assertFalse(self.calls.exists())

        missing_note_writer = self.base / "no-such-note-writer"
        result = self.run_cli(*self.apply_args(note_writer=missing_note_writer))
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            f"error: note-writer executable not found: {missing_note_writer}\n",
        )
        self.assertFalse(self.calls.exists())

    def test_wrapper_forwards_the_lane_without_credentials_or_vault_path(self):
        result = self.run_cli(*self.apply_args(language="es"), wrapper=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, self.expected_apply())
        for path in (SCRIPT, WRAPPER):
            source = path.read_text(encoding="utf-8")
            for forbidden in (
                "/home/aner/pkm", "ABS_API_KEY", "api-key", "OPENROUTER", "requests.",
                "socket.", "urllib.request",
            ):
                self.assertNotIn(forbidden, source)

    def test_no_api_key_option_is_exposed(self):
        result = self.run_cli(*self.apply_args(), "--api-key", "secret")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("unrecognized arguments: --api-key secret", result.stderr)
        self.assertFalse(self.calls.exists())

    def test_section_formats_normalize_to_seconds_and_add_download_sections(self):
        cases = (
            ("0:00-3:00", "*0-180"),
            ("00:00:03:00", "*0-180"),
            ("180-360", "*180-360"),
        )
        for index, (section, expected_section) in enumerate(cases):
            with self.subTest(section=section):
                case_dir, cache, out = self.fresh_case(f"section-{index}")
                calls = case_dir / "calls.jsonl"
                env = self.env(FAKE_CALLS=str(calls))
                result = self.run_cli(
                    *self.apply_args(
                        language="es", out_dir=out, cache=cache, section=section
                    ),
                    env=env,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stderr, "")
                self.assertEqual(
                    result.stdout, self.expected_apply(out_dir=out, cache=cache)
                )
                events = self.events(calls)
                self.assertEqual(
                    [event["tool"] for event in events],
                    ["downloader", "downloader", "transcriber", "note-writer"],
                )
                metadata_call, audio_call, transcribe_call, _ = events
                self.assertEqual(
                    metadata_call["args"],
                    ["--dump-single-json", "--skip-download", "--no-playlist", URL],
                )
                self.assertEqual(
                    audio_call["args"],
                    [
                        "-f", "bestaudio/best", "--no-playlist",
                        "--download-sections", expected_section,
                        "-o", str(cache / (VIDEO_ID + ".%(ext)s")), URL,
                    ],
                )
                audio_arg = transcribe_call["args"][
                    transcribe_call["args"].index("--audio") + 1
                ]
                self.assertEqual(audio_arg, str(cache / (VIDEO_ID + ".webm")))

    def test_max_seconds_becomes_zero_based_section(self):
        case_dir, cache, out = self.fresh_case("max-seconds")
        calls = case_dir / "calls.jsonl"
        env = self.env(FAKE_CALLS=str(calls))
        result = self.run_cli(
            *self.apply_args(
                language="es", out_dir=out, cache=cache, max_seconds=180
            ),
            env=env,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_apply(out_dir=out, cache=cache))
        metadata_call, audio_call, _, _ = self.events(calls)
        self.assertEqual(
            metadata_call["args"],
            ["--dump-single-json", "--skip-download", "--no-playlist", URL],
        )
        self.assertEqual(
            audio_call["args"],
            [
                "-f", "bestaudio/best", "--no-playlist",
                "--download-sections", "*0-180",
                "-o", str(cache / (VIDEO_ID + ".%(ext)s")), URL,
            ],
        )
        for reencode_flag in ("--extract-audio", "--audio-format", "opus"):
            self.assertNotIn(reencode_flag, audio_call["args"])

    def test_section_and_max_seconds_are_mutually_exclusive(self):
        result = self.run_cli(
            *self.preview_args("--check", section="0:00-3:00", max_seconds=60)
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn(
            "error: argument --max-seconds: not allowed with argument --section",
            result.stderr,
        )
        self.assertFalse(self.calls.exists())

    def test_invalid_sections_and_max_seconds_fail_closed(self):
        invalid_sections = (
            "",
            "3:00",
            "0:00-",
            "-3:00",
            "0:00-0:00",
            "3:00-0:00",
            "0:60-1:00",
            "abc-def",
            "1.5-3",
            "0-1-2",
            "00:00:03:00:00",
            " 0-1",
            "0-1 ",
        )
        for raw in invalid_sections:
            with self.subTest(section=raw):
                result = self.run_cli(*self.preview_args("--check", section=raw))
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
                self.assertEqual(
                    result.stderr,
                    f"error: invalid section {raw!r}: expected START-END with "
                    "end > start (seconds, M:SS or H:MM:SS)\n",
                )
                self.assertFalse(self.calls.exists())

        for raw in ("0", "-1", "1.5", "abc", " 5"):
            with self.subTest(max_seconds=raw):
                result = self.run_cli(
                    *self.preview_args("--check", max_seconds=raw)
                )
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, "")
                self.assertEqual(
                    result.stderr,
                    f"error: invalid --max-seconds {raw!r}: positive integer required\n",
                )
                self.assertFalse(self.calls.exists())

    def test_section_options_do_not_change_socket_free_previews(self):
        result = self.run_cli(
            *self.preview_args("--check", section="0:00-3:00")
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_preview("--check"))

        result = self.run_cli(
            *self.preview_args("--dry-run", max_seconds=60)
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(result.stdout, self.expected_preview("--dry-run"))

        self.assertFalse(self.calls.exists())
        self.assertEqual(list(self.cache.iterdir()), [])
        self.assertEqual(list(self.out_dir.iterdir()), [])

    def test_native_m4a_discovery_excludes_sidecar_files(self):
        for suffix in (".json", ".jsonl", ".log", ".md"):
            (self.cache / (VIDEO_ID + suffix)).write_text(
                "sidecar", encoding="utf-8"
            )
        result = self.run_cli(
            *self.apply_args(language="es"),
            env=self.env(FAKE_AUDIO_EXT="m4a"),
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertEqual(
            result.stdout,
            self.expected_apply(audio_name=f"{VIDEO_ID}.m4a"),
        )
        _, _, transcribe_call, _ = self.events()
        audio_arg = transcribe_call["args"][
            transcribe_call["args"].index("--audio") + 1
        ]
        self.assertEqual(audio_arg, str(self.cache / (VIDEO_ID + ".m4a")))
        self.assertEqual(
            (self.cache / (VIDEO_ID + ".m4a")).read_bytes(), b"fake-audio"
        )
        for suffix in (".json", ".jsonl", ".log"):
            self.assertEqual(
                (self.cache / (VIDEO_ID + suffix)).read_text(encoding="utf-8"),
                "sidecar",
            )

    def test_multiple_audio_candidates_fail_closed_and_are_kept(self):
        legacy = self.cache / (VIDEO_ID + ".opus")
        legacy.write_bytes(b"legacy-audio")
        (self.cache / (VIDEO_ID + ".json")).write_text(
            "sidecar", encoding="utf-8"
        )
        result = self.run_cli(*self.apply_args(language="es"))
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            result.stderr,
            f"error: multiple audio candidates for {VIDEO_ID}: "
            f"{VIDEO_ID}.opus, {VIDEO_ID}.webm\n",
        )
        self.assertEqual(
            self.event_shape(),
            [("downloader", "metadata"), ("downloader", "audio")],
        )
        self.assertEqual(legacy.read_bytes(), b"legacy-audio")
        self.assertEqual(
            (self.cache / (VIDEO_ID + ".webm")).read_bytes(), b"fake-audio"
        )
        self.assertEqual(list(self.out_dir.iterdir()), [])

    def test_help_documents_section_options_and_native_download(self):
        result = self.run_cli("--help")
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in (
            "--section START-END",
            "--max-seconds N",
            "--download-sections",
            "bestaudio/best",
            "no re-encode",
            "0:00-3:00",
            "180-360",
        ):
            with self.subTest(expected=expected):
                self.assertIn(expected, result.stdout)


if __name__ == "__main__":
    unittest.main()
