"""Hermetic CLI tests for the host-side PKM voice intake dispatcher.

Every root is a pytest temp directory and every Pi launch uses a fake shell
script baked by this file. No real Pi binary, vault path or state path is read.
"""

from __future__ import annotations

import json
import os
import shlex
import subprocess
import time
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "src" / "pkm-voice-intake"
DISPATCHER = SRC / "dispatcher.py"

TRANSCRIPT_SECRET = "TRANSCRIPT-MUST-NOT-LEAK-9f3a"
AUDIO_SECRET = "AUDIO-MUST-NOT-LEAK-8c2b"
TOKEN_SECRET = "TOKEN-MUST-NOT-LEAK-7d1e"

ID_ONE = "01JT0000000000000000000001"
ID_TWO = "01JT0000000000000000000002"


class Harness:
    def __init__(self, tmp_path: Path) -> None:
        self.root = tmp_path
        self.pkm_root = tmp_path / "pkm"
        self.pkm_root.mkdir(parents=True)
        self.events = tmp_path / "state" / "voice-inbox" / "events.jsonl"
        self.state = tmp_path / "state" / "dispatcher" / "state.json"
        self.lock = self.state.with_suffix(".lock")
        self.pi_log = tmp_path / "pi.log"
        self.pi_exit = tmp_path / "pi.exit"
        self.pi_sleep = tmp_path / "pi.sleep"
        self.pi_exit.write_text("0\n", encoding="utf-8")
        self.pi_sleep.write_text("0\n", encoding="utf-8")
        self.pi_bin = self._fake_pi()

    def _fake_pi(self) -> Path:
        script = self.root / "bin" / "pi"
        script.parent.mkdir(parents=True, exist_ok=True)
        log = shlex.quote(str(self.pi_log))
        exit_file = shlex.quote(str(self.pi_exit))
        sleep_file = shlex.quote(str(self.pi_sleep))
        script.write_text(
            "#!/bin/sh\n"
            "{\n"
            "  printf '%s\\n' BEGIN\n"
            "  printf 'cwd=%s\\n' \"$PWD\"\n"
            "  printf 'argv[0]=%s\\n' \"$0\"\n"
            "  n=1\n"
            '  for arg in "$@"; do\n'
            "    n=$((n + 1))\n"
            '    printf \'argv[%d]=%s\\n\' "$n" "$arg"\n'
            "  done\n"
            "  printf 'env=%s\\n' \"$(env | sort)\"\n"
            "  printf '%s\\n' END\n"
            f"}} >> {log}\n"
            f"IFS= read -r delay < {sleep_file} || delay=0\n"
            '[ -n "$delay" ] && sleep "$delay"\n'
            f"IFS= read -r code < {exit_file} || code=0\n"
            'if [ -n "${PKM_VOICE_TEST_ARTIFACT:-}" ]; then\n'
            '  printf "artifact\n" >> "${PKM_VOICE_TEST_ARTIFACT}"\n'
            'fi\n'
            'exit "${code:-0}"\n',
            encoding="utf-8",
        )
        script.chmod(0o755)
        return script

    def add_event(
        self,
        *,
        identifier: str = ID_ONE,
        stub_ref: str | None = None,
        raw_ref: str = "raw:voice-01JT0000000000000000000001",
        status: str = "created",
        transcript: str = TRANSCRIPT_SECRET,
        audio_ref: str = AUDIO_SECRET,
        token: str = TOKEN_SECRET,
    ) -> dict[str, Any]:
        self.events.parent.mkdir(parents=True, exist_ok=True)
        record: dict[str, Any] = {
            "id": identifier,
            "sha256": "a" * 64,
            "audio_ref": audio_ref,
            "transcript": transcript,
            "raw_ref": raw_ref,
            "stub_ref": stub_ref or f"/vault/voice-inbox/{identifier}.md",
            "status": status,
            "created": "2026-11-21T12:00:00+00:00",
            "token": token,
        }
        with self.events.open("a", encoding="utf-8", newline="\n") as handle:
            handle.write(json.dumps(record, ensure_ascii=False) + "\n")
        return record

    def command(self, *extra: str) -> list[str]:
        return [
            os.sys.executable,
            str(DISPATCHER),
            "--events-path",
            str(self.events),
            "--state-path",
            str(self.state),
            "--lock-path",
            str(self.lock),
            "--pkm-root",
            str(self.pkm_root),
            "--pi-bin",
            str(self.pi_bin),
            *extra,
        ]

    def environment(self, **extra: str) -> dict[str, str]:
        env = os.environ.copy()
        env["PKM_VOICE_TEST_TOKEN"] = TOKEN_SECRET
        env.update(extra)
        return env

    def run(self, *extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            self.command(*extra),
            cwd=ROOT,
            env=self.environment(),
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )


def invocations(log_path: Path) -> list[list[str]]:
    if not log_path.exists():
        return []
    blocks: list[list[str]] = []
    current: list[str] | None = None
    for line in log_path.read_text(encoding="utf-8").splitlines():
        if line == "BEGIN":
            current = []
        elif line == "END" and current is not None:
            blocks.append(current)
            current = None
        elif current is not None:
            current.append(line)
    return blocks


def argv_of(block: list[str]) -> list[str]:
    values: list[str] = []
    for line in block:
        if line.startswith("argv[") and "]=" in line:
            values.append(line.split("]=", 1)[1])
    return values


def prompt_for(record: dict[str, Any]) -> str:
    return (
        "Integrate this voice capture using the PKM vault harness: "
        f"{record['stub_ref']}. Follow AGENTS.md, evidence rules and private raw policy; "
        f"raw source: {record['raw_ref']}. "
        "Standing scoped grant (lane pkm-voice-intake, operator-approved): create or "
        "modify markdown notes under 001 - captura/ only; anything else needs "
        "explicit human approval."
    )


def test_first_run_dispatches_one_event_with_exact_argv_and_cwd(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    record = harness.add_event(identifier=ID_ONE)

    result = harness.run()

    assert result.returncode == 0, result.stderr
    blocks = invocations(harness.pi_log)
    assert len(blocks) == 1
    assert f"cwd={harness.pkm_root}" in blocks[0]
    assert argv_of(blocks[0]) == [
        str(harness.pi_bin),
        "-p",
        "--approve",
        "--session-id",
        f"pkm-voice-{ID_ONE}",
        "--",
        prompt_for(record),
    ]

    state = json.loads(harness.state.read_text(encoding="utf-8"))
    assert state["offset"] == harness.events.stat().st_size
    assert state["dispatched_ids"] == [ID_ONE]
    assert harness.state.stat().st_mode & 0o777 == 0o600
    assert f"id={ID_ONE}" in result.stderr
    assert "status=dispatched" in result.stderr


def test_second_run_dispatches_nothing(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    harness.add_event(identifier=ID_ONE)

    first = harness.run()
    assert first.returncode == 0, first.stderr
    log_after_first = harness.pi_log.read_bytes()
    state_after_first = harness.state.read_bytes()

    second = harness.run()

    assert second.returncode == 0, second.stderr
    assert harness.pi_log.read_bytes() == log_after_first
    assert harness.state.read_bytes() == state_after_first
    assert len(invocations(harness.pi_log)) == 1


def test_duplicate_event_in_file_is_skipped(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    first = harness.add_event(identifier=ID_ONE)
    harness.add_event(
        identifier=ID_ONE,
        stub_ref=first["stub_ref"],
        transcript="duplicate transcript must not launch a session",
    )

    result = harness.run()

    assert result.returncode == 0, result.stderr
    assert len(invocations(harness.pi_log)) == 1
    state = json.loads(harness.state.read_text(encoding="utf-8"))
    assert state["dispatched_ids"] == [ID_ONE]
    assert state["offset"] == harness.events.stat().st_size


def test_transcript_audio_ref_and_token_absent_from_recorded_argv(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    harness.add_event(identifier=ID_ONE)

    result = harness.run()

    assert result.returncode == 0, result.stderr
    recorded = harness.pi_log.read_text(encoding="utf-8") + result.stdout + result.stderr
    for secret in (TRANSCRIPT_SECRET, AUDIO_SECRET, TOKEN_SECRET):
        assert secret not in recorded
    assert "--api-key" not in recorded
    assert "--token" not in recorded


def test_silent_session_leaves_event_undispatched(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    stub_rel = f"001 - captura/voice-inbox/{ID_ONE}.md"
    stub = harness.pkm_root / stub_rel
    stub.parent.mkdir(parents=True, exist_ok=True)
    stub.write_text("# stub\n", encoding="utf-8")
    harness.add_event(identifier=ID_ONE, stub_ref=stub_rel)

    first = harness.run()
    assert first.returncode != 0
    assert f"id={ID_ONE}" in first.stderr
    assert "status=no_artifact" in first.stderr
    if harness.state.exists():
        state = json.loads(harness.state.read_text(encoding="utf-8"))
        assert state["dispatched_ids"] == []

    second = harness.run()
    assert second.returncode != 0
    assert len(invocations(harness.pi_log)) == 2


def test_session_artifact_marks_event_dispatched(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    stub_rel = f"001 - captura/voice-inbox/{ID_ONE}.md"
    stub = harness.pkm_root / stub_rel
    stub.parent.mkdir(parents=True, exist_ok=True)
    stub.write_text("# stub\n", encoding="utf-8")
    harness.add_event(identifier=ID_ONE, stub_ref=stub_rel)
    artifact = stub.parent / "note.md"
    env = harness.environment()
    env["PKM_VOICE_TEST_ARTIFACT"] = str(artifact)

    result = subprocess.run(
        harness.command(),
        cwd=ROOT,
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert artifact.is_file()
    state = json.loads(harness.state.read_text(encoding="utf-8"))
    assert state["dispatched_ids"] == [ID_ONE]


def test_artifact_outside_approved_roots_retains_event(tmp_path: Path) -> None:
    # The artifact lands inside the watched capture tree but outside the
    # custom-approved roots: retained for explicit human approval.
    harness = Harness(tmp_path)
    stub_rel = f"001 - captura/voice-inbox/{ID_ONE}.md"
    stub = harness.pkm_root / stub_rel
    stub.parent.mkdir(parents=True, exist_ok=True)
    stub.write_text("# stub\n", encoding="utf-8")
    harness.add_event(identifier=ID_ONE, stub_ref=stub_rel)
    artifact = stub.parent / "note.md"
    env = harness.environment()
    env["PKM_VOICE_TEST_ARTIFACT"] = str(artifact)

    result = subprocess.run(
        harness.command() + ["--approved-roots", "notes"],
        cwd=ROOT,
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    assert result.returncode != 0, result.stderr
    assert "status=outside_allowlist" in result.stderr
    assert artifact.is_file()
    if harness.state.exists():
        state = json.loads(harness.state.read_text(encoding="utf-8"))
        assert state["dispatched_ids"] == []


def test_custom_approved_roots_are_honored(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    stub_rel = "notes/inbox.md"
    stub = harness.pkm_root / stub_rel
    stub.parent.mkdir(parents=True, exist_ok=True)
    stub.write_text("# stub\n", encoding="utf-8")
    harness.add_event(identifier=ID_ONE, stub_ref=stub_rel)
    artifact = stub.parent / "note.md"
    env = harness.environment()
    env["PKM_VOICE_TEST_ARTIFACT"] = str(artifact)

    result = subprocess.run(
        harness.command() + ["--approved-roots", "notes"],
        cwd=ROOT,
        env=env,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert artifact.is_file()


def test_failed_pi_exit_leaves_event_undispatched(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    harness.pi_exit.write_text("7\n", encoding="utf-8")
    record = harness.add_event(identifier=ID_ONE)

    failed = harness.run()

    assert failed.returncode != 0
    assert f"id={ID_ONE}" in failed.stderr
    assert "status=failed" in failed.stderr
    assert "exit_code=7" in failed.stderr
    assert TRANSCRIPT_SECRET not in failed.stderr
    if harness.state.exists():
        state = json.loads(harness.state.read_text(encoding="utf-8"))
        assert state["dispatched_ids"] == []
        assert state["offset"] == 0
    else:
        state = {"dispatched_ids": [], "offset": 0}

    harness.pi_exit.write_text("0\n", encoding="utf-8")
    retried = harness.run()

    assert retried.returncode == 0, retried.stderr
    assert len(invocations(harness.pi_log)) == 2
    state = json.loads(harness.state.read_text(encoding="utf-8"))
    assert state["dispatched_ids"] == [record["id"]]
    assert state["offset"] == harness.events.stat().st_size


def test_dry_run_prints_plan_and_does_not_launch_or_write(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    record = harness.add_event(identifier=ID_ONE)
    events_before = harness.events.read_bytes()

    result = harness.run("--dry-run")

    assert result.returncode == 0, result.stderr
    assert set(result.stdout.splitlines()) == {
        f"session_id=pkm-voice-{ID_ONE}",
        f"stub_ref={record['stub_ref']}",
    }
    for secret in (TRANSCRIPT_SECRET, AUDIO_SECRET, TOKEN_SECRET, record["raw_ref"]):
        assert secret not in result.stdout
        assert secret not in result.stderr
    assert not harness.pi_log.exists()
    assert not harness.state.exists()
    assert not harness.lock.exists()
    assert harness.events.read_bytes() == events_before


def test_concurrent_runs_dispatch_once(tmp_path: Path) -> None:
    harness = Harness(tmp_path)
    harness.pi_sleep.write_text("0.5\n", encoding="utf-8")
    harness.add_event(identifier=ID_ONE)

    first = subprocess.Popen(
        harness.command(),
        cwd=ROOT,
        env=harness.environment(),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and "BEGIN" not in (
        harness.pi_log.read_text(encoding="utf-8") if harness.pi_log.exists() else ""
    ):
        time.sleep(0.01)
    assert "BEGIN" in (
        harness.pi_log.read_text(encoding="utf-8") if harness.pi_log.exists() else ""
    )

    second = subprocess.run(
        harness.command(),
        cwd=ROOT,
        env=harness.environment(),
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    first_out, first_err = first.communicate(timeout=15)

    assert first.returncode == 0, first_err
    assert second.returncode == 0, second.stderr
    assert "status=locked" in second.stderr
    assert len(invocations(harness.pi_log)) == 1
    state = json.loads(harness.state.read_text(encoding="utf-8"))
    assert state["dispatched_ids"] == [ID_ONE]
    assert first_out == ""
