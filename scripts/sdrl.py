#!/usr/bin/env python3
"""sdrl.py — SDRL (Source Driver Resolution Layer): motor de fuentes de bytes.

Una fuente es un adaptador con dos operaciones, y nada más:

    resolve(query) -> Candidate[]              # qué hay disponible y con qué procedencia
    fetch(candidate, destination) -> Artifact   # traer los bytes a un destino

El motor no sabe de dónde vienen los bytes. Sabe cuatro cosas: qué clases de
origen están declaradas en el registry, qué procedencia registra cada una, cómo
se verifica el artefacto y dónde va después:

    registry -> resolve -> fetch -> incoming/ (alta por rom-acquire.py)
                                     -> verified/<platform>/  (solo si VERIFIED)
                                     -> enrichment/inbox.jsonl (solo si VERIFIED)

Reglas que este archivo implementa y no re-implementa:

- El registro de procedencia es el de `scripts/rom-acquire.py` (`source_type` +
  `grantor` opcionales, invocado por CLI). Acá no hay una segunda copia de
  ADMITTED ni un rechazo por procedencia: la clase de origen describe de dónde
  vino un archivo, no decide si entra.
- El manifiesto de bytes de juego lo escribe `rom-acquire.py add`. Acá no hay
  una segunda copia del formato de manifiesto.
- Un firmware NO es una fuente de bytes de juego (S2/S5): nunca entra a
  `incoming/`, `verified/` ni al inbox de enrichment. Su procedencia vive al
  lado del archivo, en la config del emulador.

Uso:
    sdrl.py sources [--json]
    sdrl.py resolve --source openbios-mit [--query TEXTO]
    sdrl.py firmware --source openbios-mit [--destination RUTA]
    sdrl.py acquire --source ID [--query TEXTO] [--library DIR]
    sdrl.py promote --file RUTA --platform psx --title T \\
        [--source-type ST] [--grantor G] --verification VERIFIED [--library DIR]

Códigos de salida:
    0 ok · 2 uso inválido / fuente desconocida · 3 archivo o adaptador ausente
    7 la fuente está deshabilitada por config (SourceDisabled) — único uso de 7
    8 manifiesto inconsistente · 9 verificación no VERIFIED / artefacto no promovible
"""
from __future__ import annotations

import argparse
import hashlib
import importlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

# --- Contrato -------------------------------------------------------------
VERIFIED = "VERIFIED"
UNVERIFIED = "UNVERIFIED"

# Clase de procedencia registrada cuando no se declara ninguna; es la misma que
# aplica `rom-acquire.py` al escribir el manifiesto.
DEFAULT_SOURCE_TYPE = "manual"

KIND_GAME = "game"
KIND_FIRMWARE = "firmware"

# --- Códigos de salida (mismo dialecto que rom-acquire.py) ----------------
EXIT_OK = 0
EXIT_USAGE = 2
EXIT_MISSING = 3
EXIT_SOURCE_DISABLED = 7
EXIT_MANIFEST = 8
EXIT_UNVERIFIED = 9

# --- Rutas ----------------------------------------------------------------
DEFAULT_REGISTRY = SCRIPTS_DIR.parent / "config" / "arr-stack" / "sdrl" / "sources.json"
ROM_ACQUIRE = SCRIPTS_DIR / "rom-acquire.py"
INCOMING_DIR = "incoming"
VERIFIED_DIR = "verified"
ENRICHMENT_DIR = "enrichment"
INBOX_NAME = "inbox.jsonl"
MANIFEST_NAME = "manifest.jsonl"
ENV_ROMS_ROOT = "SDRL_ROMS_ROOT"


class SdrlError(Exception):
    """Error del motor con el código de salida que le corresponde."""

    exit_code = 1


class UnknownSource(SdrlError):
    exit_code = EXIT_USAGE


class SourceDisabled(SdrlError):
    exit_code = EXIT_SOURCE_DISABLED


class SourceUnavailable(SdrlError):
    exit_code = EXIT_MISSING


class ManifestInconsistent(SdrlError):
    exit_code = EXIT_MANIFEST


class VerificationFailed(SdrlError):
    exit_code = EXIT_UNVERIFIED


class NotPromotable(SdrlError):
    exit_code = EXIT_UNVERIFIED


def now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def library_root(library=None) -> Path:
    """Raíz del corpus: argumento > SDRL_ROMS_ROOT > ~/roms."""
    if library:
        return Path(library).expanduser()
    env = os.environ.get(ENV_ROMS_ROOT)
    if env:
        return Path(env).expanduser()
    return Path.home() / "roms"


# --- Contrato de datos ----------------------------------------------------
@dataclass
class Candidate:
    """Un origen concreto con la procedencia que el registry le reconoce."""

    source_id: str
    title: str
    platform: str
    source_type: str | None
    grantor: str | None
    kind: str = KIND_GAME
    authorization_ref: str | None = None
    expected_sha256: str | None = None
    payload: dict = field(default_factory=dict)


@dataclass
class Artifact:
    """Bytes ya transportados, con su identidad y el veredicto de verificación."""

    source_id: str
    title: str
    platform: str
    path: Path
    sha256: str
    size: int
    verification: str
    source_type: str
    grantor: str
    kind: str = KIND_GAME
    origin: str | None = None
    extra: dict = field(default_factory=dict)

    def is_verified(self) -> bool:
        return self.verification == VERIFIED


class SourceDriver:
    """Interfaz pública de un adaptador. Agregar uno no toca el motor."""

    source_id = ""
    kind = KIND_GAME

    def resolve(self, query: str) -> list[Candidate]:
        raise NotImplementedError

    def fetch(self, candidate: Candidate, destination: Path) -> Artifact:
        raise NotImplementedError


# --- Registro de procedencia (delegado) -----------------------------------
def check_gate(source_type: str | None, grantor: str | None) -> tuple[bool, str]:
    """Compatibilidad: reporta la procedencia registrada y nunca rechaza.

    Sigue delegando en `rom-acquire.py admit` (una sola verdad del registro y de
    sus valores por defecto). El primer elemento es siempre True: el motor no
    tiene un camino que convierta procedencia en rechazo.
    """
    if not ROM_ACQUIRE.is_file():
        raise SourceUnavailable(f"falta {ROM_ACQUIRE}")
    cmd = [sys.executable, str(ROM_ACQUIRE), "admit"]
    if source_type:
        cmd += ["--source-type", source_type]
    if grantor:
        cmd += ["--grantor", grantor]
    done = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if done.returncode != 0:
        raise SourceUnavailable(f"rom-acquire admit falló ({done.returncode}): {done.stderr.strip()}")
    return True, done.stdout.strip().removeprefix("PROCEDENCIA: ")


# --- Inbox de enrichment --------------------------------------------------
def inbox_path(root: Path) -> Path:
    return Path(root) / ENRICHMENT_DIR / INBOX_NAME


def read_inbox(root: Path) -> list[dict]:
    path = inbox_path(root)
    if not path.is_file():
        return []
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def append_inbox_entry(root: Path, record: dict) -> Path:
    """Una línea JSON por artefacto admitido y verificado (S4)."""
    path = inbox_path(root)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(record, ensure_ascii=False, sort_keys=True) + "\n")
    return path


def last_manifest_record(library: Path, filename: str) -> dict | None:
    """Última entrada del manifiesto de rom-acquire para ese archivo."""
    path = Path(library) / MANIFEST_NAME
    if not path.is_file():
        return None
    record = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        entry = json.loads(line)
        if entry.get("file") == filename:
            record = entry
    return record


def _jsonable(value):
    if isinstance(value, Path):
        return str(value)
    if isinstance(value, list):
        return [_jsonable(item) for item in value]
    if isinstance(value, dict):
        return {key: _jsonable(item) for key, item in value.items()}
    return value


class Engine:
    """Motor SDRL: registry + adaptadores + topología incoming/verified/inbox."""

    def __init__(self, library=None, registry=None, adapters=None):
        self.root = library_root(library)
        self.registry_path = Path(registry).expanduser() if registry else DEFAULT_REGISTRY
        self._adapters = dict(adapters or {})
        self._entries: list[dict] | None = None

    # -- registry ---------------------------------------------------------
    @property
    def entries(self) -> list[dict]:
        if self._entries is None:
            if not self.registry_path.is_file():
                raise SourceUnavailable(f"no existe el registry: {self.registry_path}")
            data = json.loads(self.registry_path.read_text(encoding="utf-8"))
            self._entries = data.get("sources", [])
        return self._entries

    def entry(self, source_id: str) -> dict:
        for entry in self.entries:
            if entry.get("id") == source_id:
                return entry
        raise UnknownSource(f"fuente desconocida: '{source_id}' (registry {self.registry_path})")

    def driver(self, source_id: str) -> SourceDriver:
        if source_id in self._adapters:
            return self._adapters[source_id]
        entry = self.entry(source_id)
        module_name = entry.get("driver")
        class_name = entry.get("driver_class")
        if not module_name or not class_name:
            raise SourceDisabled(f"la fuente '{source_id}' no tiene adaptador: es un placeholder deshabilitado")
        return getattr(importlib.import_module(module_name), class_name)()

    def gate(self, source_type: str | None, grantor: str | None) -> tuple[bool, str]:
        return check_gate(source_type, grantor)

    def enabled_entry(self, source_id: str) -> dict:
        """Entrada habilitada por config. Un placeholder apagado es exit 7.

        Es lo único que puede producir un 7 en el motor (S5): la procedencia no
        bloquea nada.
        """
        entry = self.entry(source_id)
        if not entry.get("enabled"):
            reason = entry.get("disabled_reason") or "placeholder sin fuente de bytes decidida"
            raise SourceDisabled(f"la fuente '{source_id}' está deshabilitada: {reason}")
        return entry

    # -- contrato ---------------------------------------------------------
    def resolve(self, source_id: str, query: str = "") -> list[Candidate]:
        entry = self.enabled_entry(source_id)
        driver = self.driver(source_id)
        candidates = driver.resolve(query)
        for candidate in candidates:
            if not candidate.source_id:
                candidate.source_id = source_id
            # El registry manda: la procedencia declarada por el adaptador se
            # alinea con la registrada. Sin rechazo, sólo normalización.
            candidate.source_type = entry.get("source_type")
            candidate.grantor = entry.get("grantor")
        return candidates

    def acquire(self, candidate: Candidate) -> Artifact:
        """Bytes de juego: fetch a un staging temporal y alta por rom-acquire.py add."""
        if candidate.kind != KIND_GAME:
            raise NotPromotable(
                f"'{candidate.source_id}' es {candidate.kind}: "
                "las fuentes de firmware no entran al corpus de ROMs"
            )
        driver = self.driver(candidate.source_id)
        staging = Path(tempfile.mkdtemp(prefix="sdrl-stage-"))
        try:
            artifact = driver.fetch(candidate, staging)
            artifact.path = Path(artifact.path)
            if not artifact.path.is_file():
                raise SourceUnavailable(
                    f"el adaptador de '{candidate.source_id}' no escribió bytes en {staging}"
                )
            return self._admit_into_incoming(artifact, candidate)
        finally:
            shutil.rmtree(staging, ignore_errors=True)

    def _admit_into_incoming(self, artifact: Artifact, candidate: Candidate) -> Artifact:
        incoming = self.root / INCOMING_DIR
        cmd = [
            sys.executable, str(ROM_ACQUIRE), "add",
            "--file", str(artifact.path),
            "--platform", artifact.platform or candidate.platform,
            "--library", str(incoming),
        ]
        if artifact.source_type:
            cmd += ["--source-type", artifact.source_type]
        if artifact.grantor:
            cmd += ["--grantor", artifact.grantor]
        if candidate.authorization_ref:
            cmd += ["--ref", candidate.authorization_ref]
        done = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if done.returncode != 0:
            raise SourceUnavailable(f"rom-acquire add falló ({done.returncode}): {done.stderr.strip()}")
        record = last_manifest_record(incoming, artifact.path.name)
        if record is None:
                raise ManifestInconsistent(
                    f"rom-acquire add no registró {artifact.path.name} en {incoming / MANIFEST_NAME}"
                )
        # The manifest stores library-relative relpaths (portable across
        # restores); the engine works with filesystem paths, so resolve
        # relative entries against the library dir. Legacy absolute lines
        # keep verifying untouched.
        relpath = Path(record["relpath"])
        artifact.path = (relpath if relpath.is_absolute()
                         else (incoming / relpath).resolve())
        artifact.sha256 = record["sha256"]
        artifact.size = record["size"]
        return artifact

    def firmware(self, source_id: str, query: str = "", destination=None) -> Artifact:
        """Firmware: fuera del corpus, con procedencia al lado del archivo."""
        entry = self.enabled_entry(source_id)
        if entry.get("kind") != KIND_FIRMWARE:
            raise NotPromotable(f"'{source_id}' no es una fuente de firmware")
        target = destination or entry.get("destination")
        if not target:
            raise UnknownSource(f"la fuente '{source_id}' no declara destino de firmware")
        destination_path = Path(target).expanduser()
        if self._inside_library(destination_path):
            raise NotPromotable(
                f"{destination_path} está dentro del corpus de ROMs: el firmware vive fuera "
                "(config del emulador, no biblioteca)"
            )
        candidates = self.resolve(source_id, query)
        if not candidates:
            raise SourceUnavailable(f"'{source_id}' no resolvió ningún candidato")
        artifact = self.driver(source_id).fetch(candidates[0], destination_path)
        if not artifact.is_verified():
            raise VerificationFailed(
                f"firmware de '{source_id}' no pasó la verificación ({artifact.verification})"
            )
        return artifact

    def promote(self, artifact: Artifact) -> Path:
        """Copia a verified/<platform>/ y encola enrichment, solo si VERIFIED."""
        if artifact.kind != KIND_GAME:
            raise NotPromotable(
                f"'{artifact.source_id}' es {artifact.kind}: nunca entra a verified/ ni al inbox de enrichment"
            )
        if not artifact.is_verified():
            raise VerificationFailed(
                f"no se promueve sin verificación {VERIFIED} "
                f"(verificación observada: {artifact.verification})"
            )
        source = Path(artifact.path)
        if not source.is_file():
            raise SourceUnavailable(f"no existe el artefacto admitido: {source}")
        destination_dir = self.root / VERIFIED_DIR / artifact.platform
        destination_dir.mkdir(parents=True, exist_ok=True)
        destination = destination_dir / source.name
        staged = destination.with_name(destination.name + ".sdrl-tmp")
        shutil.copy2(source, staged)
        os.replace(staged, destination)
        promoted_sha = sha256_file(destination)
        if promoted_sha != artifact.sha256:
            raise ManifestInconsistent(
                f"hash distinto tras promover {destination.name}: "
                f"esperado {artifact.sha256}, actual {promoted_sha}"
            )
        record = {
            "ts": now(),
            "sha256": promoted_sha,
            "platform": artifact.platform,
            "title": artifact.title,
            "source_type": artifact.source_type,
            "grantor": artifact.grantor,
            "verification": artifact.verification,
            "path": str(destination),
        }
        already = any(
            entry.get("sha256") == promoted_sha and entry.get("platform") == artifact.platform
            for entry in read_inbox(self.root)
        )
        if not already:
            append_inbox_entry(self.root, record)
        return destination

    def _inside_library(self, path: Path) -> bool:
        try:
            Path(path).expanduser().resolve().relative_to(self.root.resolve())
        except ValueError:
            return False
        return True


# --- CLI ------------------------------------------------------------------
def cmd_sources(args) -> int:
    entries = Engine(registry=args.registry).entries
    if args.json:
        print(json.dumps({"sources": entries}, ensure_ascii=False, indent=2, sort_keys=True))
        return EXIT_OK
    for entry in entries:
        state = "ON " if entry.get("enabled") else "OFF"
        print(
            f"{state} {entry.get('id', '?'):<18} {entry.get('kind', '?'):<9} "
            f"{entry.get('platform', '?'):<5} {entry.get('source_type') or '-'} / {entry.get('grantor') or '-'}"
        )
        if not entry.get("enabled") and entry.get("disabled_reason"):
            print(f"    {entry['disabled_reason']}")
    return EXIT_OK


def cmd_resolve(args) -> int:
    engine = Engine(registry=args.registry)
    candidates = engine.resolve(args.source, args.query or "")
    print(
        json.dumps(_jsonable([asdict(candidate) for candidate in candidates]), ensure_ascii=False, indent=2)
    )
    return EXIT_OK


def cmd_firmware(args) -> int:
    engine = Engine(registry=args.registry)
    artifact = engine.firmware(args.source, destination=args.destination)
    print(f"firmware {artifact.path}")
    print(f"  sha256 {artifact.sha256}")
    print(f"  origen {artifact.source_type} / {artifact.grantor}")
    print(f"  verificación {artifact.verification}")
    return EXIT_OK


def cmd_acquire(args) -> int:
    engine = Engine(library=args.library, registry=args.registry)
    candidates = engine.resolve(args.source, args.query or "")
    if not candidates:
        raise SourceUnavailable(f"'{args.source}' no resolvió ningún candidato")
    artifact = engine.acquire(candidates[0])
    print(json.dumps(_jsonable(asdict(artifact)), ensure_ascii=False, indent=2, sort_keys=True))
    return EXIT_OK


def cmd_promote(args) -> int:
    engine = Engine(library=args.library)
    source = Path(args.file).expanduser()
    exists = source.is_file()
    artifact = Artifact(
        source_id=args.source_id or "manual",
        title=args.title,
        platform=args.platform,
        path=source,
        sha256=sha256_file(source) if exists else "",
        size=source.stat().st_size if exists else 0,
        verification=args.verification,
        source_type=args.source_type or DEFAULT_SOURCE_TYPE,
        grantor=(args.grantor or "").strip(),
        kind=KIND_GAME,
    )
    destination = engine.promote(artifact)
    print(f"promovido {destination}")
    print(f"  inbox {inbox_path(engine.root)}")
    return EXIT_OK


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="SDRL — motor de fuentes de bytes (resolve/fetch por adaptador)."
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    def registry_arg(sp):
        sp.add_argument("--registry", default=None, help=f"registry JSON (default {DEFAULT_REGISTRY})")

    so = sub.add_parser("sources", help="lista el registry y el estado de cada fuente")
    so.add_argument("--json", action="store_true")
    registry_arg(so)
    so.set_defaults(func=cmd_sources)

    re_ = sub.add_parser("resolve", help="candidatos de una fuente")
    re_.add_argument("--source", required=True)
    re_.add_argument("--query", default="")
    registry_arg(re_)
    re_.set_defaults(func=cmd_resolve)

    fw = sub.add_parser("firmware", help="trae un firmware fuera del corpus, con procedencia")
    fw.add_argument("--source", required=True)
    fw.add_argument("--destination", default=None)
    registry_arg(fw)
    fw.set_defaults(func=cmd_firmware)

    ac = sub.add_parser("acquire", help="bytes de juego: staging + alta por rom-acquire.py")
    ac.add_argument("--source", required=True)
    ac.add_argument("--query", default="")
    ac.add_argument("--library", default=None, help=f"raíz del corpus (default SDRL_ROMS_ROOT o ~/roms)")
    registry_arg(ac)
    ac.set_defaults(func=cmd_acquire)

    pr = sub.add_parser("promote", help="copia a verified/ y encola enrichment (solo VERIFIED)")
    pr.add_argument("--file", required=True)
    pr.add_argument("--platform", required=True)
    pr.add_argument("--title", required=True)
    pr.add_argument("--source-type", help=f"clase de origen registrada (defecto {DEFAULT_SOURCE_TYPE})")
    pr.add_argument("--grantor", help="quién otorgó el derecho; se registra si se declara")
    pr.add_argument("--verification", required=True, choices=[VERIFIED, UNVERIFIED])
    pr.add_argument("--source-id", default=None)
    pr.add_argument("--library", default=None)
    pr.set_defaults(func=cmd_promote)

    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.func(args)
    except SdrlError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return exc.exit_code


if __name__ == "__main__":
    sys.exit(main())
