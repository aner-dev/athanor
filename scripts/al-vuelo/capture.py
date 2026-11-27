#!/usr/bin/env python3
"""al-vuelo capture CLI: locator + audio -> voice note stub in a named vault.

The CLI reuses the existing transcript pipeline unchanged:
  * scripts/podcast-transcribe.py performs the only ASR (injectable module);
  * scripts/spoken-source-curate.py freezes snapshot/worksheet/manifest;
  * scripts/spoken-pkm-bridge.py's frontmatter conventions are mirrored for
    the capture stub (it is read-only here and never invoked to write).

Modes:
  --check    validate locator, registry and Komga state; read-only
  --dry-run  print planned artifact paths; read-only
  --apply    run ASR in a system temp dir, freeze artifacts, write one note

There is no default vault root, no credential flag, no Komga write, no OCR or
vision step, and no cluster access. --apply additionally requires the explicit
one-process grant AL_VUELO_VAULT_WRITE=1.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Mapping

import komga_state
import locator
from locator import CALLOUTS, COLORS, Locator

REPO_ROOT = Path(__file__).resolve().parents[2]
TRANSCRIBE = REPO_ROOT / "scripts" / "podcast-transcribe.py"
CURATE = REPO_ROOT / "scripts" / "spoken-source-curate.py"
WRITE_GRANT_ENV = "AL_VUELO_VAULT_WRITE"
TIMESTAMP_RE = re.compile(r"^\[\d{2}:[0-5]\d:[0-5]\d\]\s+\S")
SAFE_SCALAR_RE = re.compile(r"^[A-Za-z0-9_./:@+=-]+$")
LANGUAGES = ("es", "en")

EXIT_INPUT = 2
EXIT_UNREGISTERED = 3
EXIT_STATE = 4
EXIT_WRITE = 5
EXIT_PIPELINE = 6


class CaptureError(Exception):
    exit_code = EXIT_INPUT


class UnregisteredWork(CaptureError):
    exit_code = EXIT_UNREGISTERED


class StateError(CaptureError):
    exit_code = EXIT_STATE


class WriteError(CaptureError):
    exit_code = EXIT_WRITE


class PipelineError(CaptureError):
    exit_code = EXIT_PIPELINE


@dataclass(frozen=True)
class Paths:
    snapshot: Path
    worksheet: Path
    manifest: Path
    note: Path


@dataclass(frozen=True)
class Plan:
    args: argparse.Namespace
    found: Locator
    work: dict[str, Any]
    state: komga_state.KomgaState
    paths: Paths
    slug: str
    date: str
    source_id: str


def scalar(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    text = str(value)
    if SAFE_SCALAR_RE.fullmatch(text):
        return text
    return json.dumps(text, ensure_ascii=False)


def slugify(text: str) -> str:
    normalized = unicodedata.normalize("NFKD", text)
    ascii_text = "".join(c for c in normalized if not unicodedata.combining(c))
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_text.lower()).strip("-")
    if not slug:
        raise CaptureError("invalid work title: no usable ASCII slug")
    return slug


def load_works(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise CaptureError(f"cannot read works registry: {path}") from exc
    if not isinstance(data, dict) or data.get("schema_version") not in (1, "1"):
        raise CaptureError("invalid works registry: schema_version 1 is required")
    works = data.get("works")
    if not isinstance(works, dict):
        raise CaptureError("invalid works registry: works must be an object")
    return works


def registered_work(works: Mapping[str, Any], found: Locator) -> dict[str, Any]:
    entry = works.get(found.work_id)
    if not isinstance(entry, dict):
        raise UnregisteredWork(f"unregistered work: {found.work_id}")
    for key in ("title", "author", "language", "komga_book_id"):
        if not isinstance(entry.get(key), (str, int)) or isinstance(entry.get(key), bool):
            raise CaptureError(f"registered work {found.work_id}: {key} is required")
        if not str(entry[key]).strip():
            raise CaptureError(f"registered work {found.work_id}: {key} is required")
    declared_kind = entry.get("kind")
    if declared_kind is not None and declared_kind != found.kind:
        raise CaptureError(
            f"work kind mismatch: locator={found.kind} registry={declared_kind}"
        )
    language = str(entry["language"]).strip()
    if language not in LANGUAGES:
        raise CaptureError(
            f"unsupported language {language!r} in registry (expected {', '.join(LANGUAGES)})"
        )
    return entry


def build_plan(args: argparse.Namespace, env: Mapping[str, str]) -> Plan:
    found = locator.load(Path(args.locator))
    works = load_works(Path(args.works))
    work = registered_work(works, found)

    audio = Path(args.audio)
    if not audio.is_file():
        raise CaptureError(f"audio file not found: {audio}")

    vault = Path(args.vault)
    if not vault.is_absolute():
        raise CaptureError("--vault must be an explicit absolute path")
    if args.apply and env.get(WRITE_GRANT_ENV) != "1":
        raise CaptureError(
            f"--apply requires explicit vault write grant {WRITE_GRANT_ENV}=1"
        )

    try:
        state = komga_state.fetch_state(work, found, env)
    except komga_state.KomgaStateError as exc:
        if isinstance(exc, komga_state.CredentialError):
            raise CaptureError(str(exc)) from exc
        raise StateError(str(exc)) from exc

    source_id = found.source_id
    date = datetime.now(timezone.utc).date().isoformat()
    chapter, page = found.chapter, found.page
    slug = slugify(f"{work['title']} c{chapter} p{page}")
    sources = vault / "anexos" / "fuentes-audio"
    paths = Paths(
        snapshot=sources / f"{slug}.md",
        worksheet=sources / f"{slug}.worksheet.md",
        manifest=sources / "manifest.jsonl",
        note=vault / "001 - captura" / f"{date}-{slug}-al-vuelo.md",
    )
    if paths.note.exists():
        raise WriteError(f"output already exists: {paths.note}")
    check_manifest_duplicate(paths.manifest, f"{source_id}:capture")
    return Plan(args, found, work, state, paths, slug, date, source_id)


def check_manifest_duplicate(manifest: Path, row_id: str) -> None:
    if not manifest.exists():
        return
    try:
        lines = manifest.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError) as exc:
        raise WriteError(f"cannot read manifest: {manifest}") from exc
    for number, line in enumerate(lines, start=1):
        if not line.strip():
            continue
        try:
            entry = json.loads(line)
        except json.JSONDecodeError as exc:
            raise WriteError(f"invalid manifest line {number} in {manifest}") from exc
        if isinstance(entry, dict) and entry.get("id") == row_id:
            raise WriteError(f"duplicate capture id: {row_id}")


def curate_module() -> Any:
    spec = importlib.util.spec_from_file_location("spoken_source_curate", CURATE)
    if spec is None or spec.loader is None:
        raise PipelineError(f"cannot load existing curator: {CURATE}")
    module = importlib.util.module_from_spec(spec)
    # Dataclass decorators resolve annotations via sys.modules[__module__].
    sys.modules[spec.name] = module
    try:
        spec.loader.exec_module(module)
    except Exception as exc:
        sys.modules.pop(spec.name, None)
        raise PipelineError(f"cannot load existing curator: {CURATE}: {exc}") from exc
    return module


def subprocess_env() -> dict[str, str]:
    env = os.environ.copy()
    # The adapter has already consumed the credential; downstream pipeline
    # processes must never inherit it.
    env.pop(komga_state.KEY_ENV, None)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def run_external(command: list[str], label: str) -> subprocess.CompletedProcess:
    result = subprocess.run(
        command, capture_output=True, text=True, check=False, env=subprocess_env()
    )
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip() or "no diagnostic"
        raise PipelineError(f"{label} failed: {detail}")
    return result


def prepare_transcript(plan: Plan, raw_text: str) -> tuple[str, str, list[str]]:
    lines = raw_text.splitlines(keepends=True)
    if not lines or lines[0].rstrip("\r\n") != "---":
        raise PipelineError("existing transcript has no frontmatter")
    try:
        closing = next(
            index for index in range(1, len(lines)) if lines[index].rstrip("\r\n") == "---"
        )
    except StopIteration as exc:
        raise PipelineError("existing transcript has no closing frontmatter delimiter") from exc
    prepared_lines = (
        lines[:1]
        + [f"id: {plan.source_id}\n", f"source_id: {plan.source_id}\n"]
        + lines[1:]
    )
    body = "".join(prepared_lines[closing + 2 :])
    snippets = [
        line.rstrip("\r\n")
        for line in body.splitlines()
        if TIMESTAMP_RE.match(line.rstrip("\r\n"))
    ]
    if not snippets:
        raise PipelineError("existing transcript returned no timestamped lines")
    text = "".join(prepared_lines)
    return text, hashlib.sha256(text.encode("utf-8")).hexdigest(), snippets


def transcribe(plan: Plan, temporary: Path) -> tuple[Path, str, list[str]]:
    spec = temporary / "title.json"
    spec.write_text(
        json.dumps(
            {
                "schema_version": 1,
                "identity": {"p0": plan.source_id},
                "metadata": {
                    "title": str(plan.work["title"]),
                    "authors": [str(plan.work["author"])],
                    "language": str(plan.work["language"]),
                },
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    raw_md = temporary / "raw-transcript.md"
    run_external(
        [
            sys.executable, str(TRANSCRIBE),
            "--spec", str(spec),
            "--audio", str(Path(plan.args.audio)),
            "--out-md", str(raw_md),
            "--model", plan.args.model,
            "--whisper-module", plan.args.whisper_module,
        ],
        "existing transcript pipeline",
    )
    try:
        raw_text = raw_md.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise PipelineError(f"cannot read transcript output: {raw_md}") from exc
    text, digest, snippets = prepare_transcript(plan, raw_text)
    prepared = temporary / "transcript.md"
    try:
        prepared.write_text(text, encoding="utf-8", newline="")
    except OSError as exc:
        raise PipelineError(f"cannot stage transcript for curator: {exc}") from exc
    return prepared, digest, snippets


def freeze_with_existing_curator(plan: Plan, prepared: Path) -> None:
    run_external(
        [
            sys.executable, str(CURATE), "--apply",
            "--transcript", str(prepared),
            "--title", f"{plan.work['title']} c{plan.found.chapter} p{plan.found.page}",
            "--source-url",
            f"komga:book/{plan.state.book_id}/chapter/{plan.found.chapter}/page/{plan.found.page}",
            "--source-id", plan.source_id,
            "--out-dir", str(Path(plan.args.vault)),
            "--model", plan.args.model,
            "--language", str(plan.work["language"]),
            "--snippet-count", "1",
        ],
        "existing source curator",
    )


def render_note(plan: Plan, snippets: list[str], transcript_sha256: str) -> str:
    found, work, state = plan.found, plan.work, plan.state
    callout = CALLOUTS[plan.args.color]
    title = str(work["title"])
    frontmatter = [
        ("id", plan.source_id),
        ("origen", "voz"),
        ("type", "fleeting"),
        ("status", "routing-stub"),
        ("work_id", found.work_id),
        ("title", title),
        ("author", str(work["author"])),
        ("kind", found.kind),
        ("chapter", found.chapter),
        ("page", found.page),
    ]
    if found.fragment is not None:
        frontmatter.append(("fragment", found.fragment))
    frontmatter += [
        ("sha256", found.sha256),
        ("transcript_sha256", transcript_sha256),
        ("progress_source", found.progress_source),
        ("progress_percentage", state.percentage),
        ("color", plan.args.color),
        ("source_id", plan.source_id),
        ("date", plan.date),
    ]
    lines = ["---"]
    lines.extend(f"{key}: {scalar(value)}" for key, value in frontmatter)
    lines += [
        "---",
        "",
        f"# {title} — capítulo {found.chapter}, página {found.page}",
        "",
        f"- author: {scalar(str(work['author']))}",
        f"- kind: {found.kind}, chapter: {found.chapter}, page: {found.page}",
    ]
    if found.fragment is not None:
        lines.append(f"- fragment: {scalar(found.fragment)}")
    lines += [
        "",
        f"> [!{callout}]+ {plan.args.color}",
        "> La página y el color son metadatos de la nota; no se leen del lector.",
        f"> Página {found.page}: idea hablada, sin OCR ni visión.",
        "",
        "## Transcripción (evidencia T3)",
        "",
    ]
    lines.extend(snippets)
    lines += ["", "## Ideas derivadas [!]", ""]
    for snippet in snippets:
        stamp = snippet.split("]", 1)[0][1:]
        lines.append(
            f"- [!] idea derivada de {stamp}, pendiente de revisión humana; "
            "no afirmada como hecho de la obra."
        )
    lines += [
        "",
        "## Verificación",
        "",
        f"- raw_ref: {plan.paths.snapshot.relative_to(Path(plan.args.vault))}",
        f"- worksheet_ref: {plan.paths.worksheet.relative_to(Path(plan.args.vault))}",
        f"- transcript_sha256: {transcript_sha256}",
        f"- locator_sha256: {found.sha256}",
        "",
    ]
    return "\n".join(lines)


def write_new(path: Path, text: str) -> None:
    """Create one file atomically; never overwrite an existing note."""
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        raise WriteError(f"cannot create directory {path.parent}: {exc}") from exc
    descriptor, temporary = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.link(temporary, path)
    except FileExistsError as exc:
        raise WriteError(f"output already exists: {path}") from exc
    except OSError as exc:
        raise WriteError(f"cannot write {path}: {exc}") from exc
    finally:
        try:
            os.unlink(temporary)
        except OSError:
            pass
    print(f"wrote: {path}")


def append_manifest_row(plan: Plan, row: dict[str, Any]) -> None:
    row_id = str(row["id"])
    check_manifest_duplicate(plan.paths.manifest, row_id)
    entry = curate_module().manifest_line(row)
    try:
        plan.paths.manifest.parent.mkdir(parents=True, exist_ok=True)
        with plan.paths.manifest.open("a", encoding="utf-8", newline="") as handle:
            handle.write(entry)
    except OSError as exc:
        raise WriteError(f"cannot append manifest {plan.paths.manifest}: {exc}") from exc
    print(f"appended: {plan.paths.manifest} id={row_id}")


def apply(plan: Plan) -> None:
    with tempfile.TemporaryDirectory(prefix="al-vuelo-asr-", dir="/tmp") as scratch:
        prepared, transcript_sha256, snippets = transcribe(plan, Path(scratch))
        freeze_with_existing_curator(plan, prepared)
    note_text = render_note(plan, snippets, transcript_sha256)
    write_new(plan.paths.note, note_text)
    found, work, state = plan.found, plan.work, plan.state
    row = {
        "schema": "al-vuelo/v1",
        "id": f"{plan.source_id}:capture",
        "source_id": plan.source_id,
        "title": str(work["title"]),
        "work_id": found.work_id,
        "author": str(work["author"]),
        "kind": found.kind,
        "chapter": found.chapter,
        "page": found.page,
        "fragment": found.fragment,
        "locator_sha256": found.sha256,
        "transcript_sha256": transcript_sha256,
        "progress_source": found.progress_source,
        "progress_percentage": state.percentage,
        "color": plan.args.color,
        "note": str(plan.paths.note.relative_to(Path(plan.args.vault))),
        "snapshot": str(plan.paths.snapshot.relative_to(Path(plan.args.vault))),
        "date": plan.date,
    }
    append_manifest_row(plan, row)
    print(f"apply: complete source_id={plan.source_id} snippets={len(snippets)}")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Capture a spoken idea on a located book/comic/manga page into an "
            "authorized vault, reusing the existing transcript pipeline."
        ),
        epilog=(
            "--check and --dry-run never write to the vault. --apply requires "
            f"{WRITE_GRANT_ENV}=1 and an explicit absolute --vault. The Komga "
            "base URL and API key are read only from the process environment."
        ),
    )
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--check", action="store_true", help="validate and print a summary")
    modes.add_argument("--dry-run", action="store_true", help="print planned paths without writing")
    modes.add_argument("--apply", action="store_true", help="write the note, artifacts and manifest row")
    parser.add_argument("--locator", required=True, metavar="JSON", help="locator contract file")
    parser.add_argument("--audio", required=True, metavar="PATH", help="local audio file")
    parser.add_argument("--works", required=True, metavar="JSON", help="registered works registry")
    parser.add_argument("--vault", required=True, metavar="DIR", help="explicit authorized vault root")
    parser.add_argument("--color", choices=COLORS, default="idea", help="note callout color (default: idea)")
    parser.add_argument("--model", default="base", help="existing ASR model (default: base)")
    parser.add_argument(
        "--whisper-module", default="faster_whisper",
        help="existing pipeline's WhisperModel module (default: faster_whisper)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        plan = build_plan(args, os.environ)
        if args.check:
            print(
                f"ok {plan.source_id} sha256={plan.found.sha256} work={plan.found.work_id} "
                f"kind={plan.found.kind} chapter={plan.found.chapter} page={plan.found.page} "
                f"progress={plan.state.percentage:g}%"
            )
        elif args.dry_run:
            print(f"dry-run: {plan.paths.snapshot} (snapshot)")
            print(f"dry-run: {plan.paths.worksheet} (worksheet)")
            print(f"dry-run: {plan.paths.note} (note)")
            print(f"dry-run: {plan.paths.manifest} (append)")
            print("dry-run: no files written")
        else:
            apply(plan)
    except locator.LocatorError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return EXIT_INPUT
    except CaptureError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return exc.exit_code
    return 0


if __name__ == "__main__":
    sys.exit(main())
