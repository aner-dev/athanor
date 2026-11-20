#!/usr/bin/env python3
"""sdrl_romarr_bridge.py — puente de staging ROMarr → SDRL, sin API y sin segundo writer.

ROMarr fue medido en sandbox como referencia: su Manual Import es un flujo de
UI y no hay endpoint de import medido (`docs/research/romarr-evaluation.md` §3.2). Lo que
este adaptador hace es menos y más auditable: enumerar archivos que ROMarr (o el
operador) ya dejó en un directorio de staging —`/downloads/rom-hub` por defecto—,
llevarlos al staging del `Engine`, verificarlos con `sdrl_dats.verify_file` y
dejar que el engine haga `acquire` y `promote`.

Contrato:

    resolve(query) -> Candidate[]        # afirmaciones sobre archivos staged
    fetch(candidate, destination) -> Artifact   # link(2) o copia, nunca move

Fronteras que este módulo no cruza:

- **La identidad es el DAT**, con tamaño + CRC32 y MD5/SHA1 cuando el DAT los
  declara. Sin `VERIFIED` no hay promoción; el veredicto sale de `verify_file`.
- **El original no se mueve ni se borra.** `link(2)` primero; si el destino está en
  otro filesystem, `copy2`. No existe modo `move`.
- **`media/games` tiene un solo writer** (gestor DAT, ADR-129 §2). El bridge
  rechaza una raíz de corpus o un destino de staging debajo de `media/games`.
- **La procedencia la registra el engine**: `rom-acquire.py add` escribe el
  manifiesto y `promote` escribe el inbox. Acá no hay segunda tabla de clases.

Uso:
    sdrl_romarr_bridge.py --dat REDUMP.dat --platform psx \\
        [--staging-dir DIR] [--library DIR] [--registry JSON]

Códigos de salida (mismo dialecto que `sdrl.py`):
    0 ok · 2 uso inválido / raíz bajo media/games · 3 staging, DAT o archivo ausente
    7 fuente deshabilitada en el registry · 8 manifiesto inconsistente
    9 algún archivo no pasó el DAT (sin artefacto promovido para ese archivo)
"""
from __future__ import annotations

import argparse
import os
import shutil
import sys
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from sdrl import (  # noqa: E402
    DEFAULT_REGISTRY,
    DEFAULT_SOURCE_TYPE,
    EXIT_MISSING,
    EXIT_OK,
    EXIT_UNVERIFIED,
    EXIT_USAGE,
    KIND_GAME,
    UNVERIFIED,
    VERIFIED,
    Artifact,
    Candidate,
    Engine,
    SdrlError,
    library_root,
    NotPromotable,
    SourceDriver,
    SourceUnavailable,
    sha256_file,
)
from sdrl_dats import DatError, load_dat, verify_file  # noqa: E402

SOURCE_ID = "romarr-staging"
DEFAULT_STAGING_DIR = Path("/downloads/rom-hub")
ENV_STAGING_DIR = "SDRL_ROMARR_STAGING_DIR"
ENV_DAT = "SDRL_ROMARR_DAT"
PAYLOAD_STAGED_PATH = "staged_path"


class BridgeUsageError(SdrlError):
    """Uso inválido del bridge, con el código 2 del dialecto SDRL."""

    exit_code = EXIT_USAGE


def _env_path(name: str) -> Path | None:
    raw = os.environ.get(name, "").strip()
    return Path(raw).expanduser() if raw else None


def _under_media_games(path: Path) -> bool:
    """Cualquier punto de `.../media/games/...` queda fuera de este bridge."""
    parts = Path(path).expanduser().resolve().parts
    return any(
        parts[index] == "media" and parts[index + 1] == "games"
        for index in range(len(parts) - 1)
    )


def _reject_media_games(path: Path, role: str, error_type) -> None:
    if _under_media_games(path):
        raise error_type(
            f"{role} {path} está bajo media/games: el único writer de esa biblioteca "
            "es el gestor DAT (ADR-129 §2); el bridge escribe sólo en staging y verified/"
        )


def _link_or_copy(source: Path, target: Path) -> str:
    """Hardlink preferido; copy2 si link(2) no cruza el filesystem. Nunca move."""
    try:
        os.link(source, target)
    except OSError:
        try:
            shutil.copy2(source, target)
        except OSError as exc:
            raise SourceUnavailable(f"no se pudo link ni copiar {source} → {target}: {exc}") from exc
        return "copy"
    return "hardlink"


def _staged_path(candidate: Candidate, staging_dir: Path) -> Path:
    raw = (candidate.payload or {}).get(PAYLOAD_STAGED_PATH)
    if not raw:
        raise SourceUnavailable(
            f"el candidato '{candidate.title}' no declara {PAYLOAD_STAGED_PATH}: "
            "use RomarrStagingDriver.resolve() para enumerar el staging"
        )
    path = Path(raw).expanduser()
    try:
        path.resolve().relative_to(staging_dir.resolve())
    except ValueError:
        raise SourceUnavailable(
            f"{path} está fuera del directorio de staging {staging_dir}: "
            "este driver sólo lee archivos staged declarados por resolve()"
        ) from None
    if not path.is_file():
        raise SourceUnavailable(f"no existe el archivo staged: {path}")
    return path


class RomarrStagingDriver(SourceDriver):
    """Archivos ya staged por ROMarr, verificados contra un DAT local. Sin red."""

    source_id = SOURCE_ID
    kind = KIND_GAME

    def __init__(self, staging_dir=None, dat_path=None, platform=None):
        self.staging_dir = (
            Path(staging_dir).expanduser() if staging_dir
            else (_env_path(ENV_STAGING_DIR) or DEFAULT_STAGING_DIR)
        )
        self.dat_path = Path(dat_path).expanduser() if dat_path else _env_path(ENV_DAT)
        self.platform = platform

    def resolve(self, query: str = "") -> list[Candidate]:
        if not self.staging_dir.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de staging {self.staging_dir} "
                f"(--staging-dir o {ENV_STAGING_DIR}); este adapter no descarga nada"
            )
        needle = (query or "").strip().lower()
        files = sorted(
            (
                path for path in self.staging_dir.iterdir()
                if path.is_file() and (not needle or needle in path.name.lower())
            ),
            key=lambda path: path.name,
        )
        return [
            Candidate(
                source_id=SOURCE_ID,
                title=path.stem,
                platform=self.platform,
                source_type=DEFAULT_SOURCE_TYPE,
                grantor="",
                kind=KIND_GAME,
                payload={
                    PAYLOAD_STAGED_PATH: str(path),
                    "staging_dir": str(self.staging_dir),
                    "dat_path": str(self.dat_path) if self.dat_path else None,
                },
            )
            for path in files
        ]

    def fetch(self, candidate: Candidate, destination) -> Artifact:
        destination = Path(destination).expanduser()
        _reject_media_games(destination, "destino de staging", NotPromotable)
        staged = _staged_path(candidate, self.staging_dir)
        dat_path = (
            (candidate.payload or {}).get("dat_path") or self.dat_path or _env_path(ENV_DAT)
        )
        if not dat_path:
            raise SourceUnavailable(f"sin DAT: pase --dat o defina {ENV_DAT}; sin DAT no hay promoción")
        dat = load_dat(Path(dat_path).expanduser())

        destination.mkdir(parents=True, exist_ok=True)
        target = destination / staged.name
        if target.exists():
            raise SourceUnavailable(f"ya existe el destino de staging: {target}")
        link_mode = _link_or_copy(staged, target)

        # Unica fuente del veredicto: el helper comparte tamaño + CRC32 (y MD5/SHA1
        # declarados). Un nombre que "parece" del DAT no prueba nada.
        result = verify_file(target, dat)
        verification = VERIFIED if result.ok else UNVERIFIED
        return Artifact(
            source_id=candidate.source_id or SOURCE_ID,
            title=candidate.title,
            platform=candidate.platform or self.platform,
            path=target,
            sha256=sha256_file(target),
            size=target.stat().st_size,
            verification=verification,
            source_type=candidate.source_type or DEFAULT_SOURCE_TYPE,
            grantor=candidate.grantor or "",
            kind=KIND_GAME,
            origin=str(self.staging_dir),
            extra={
                "link_mode": link_mode,
                "staged_path": str(staged),
                "staging_dir": str(self.staging_dir),
                "dat": str(dat.path),
                "checked": list(result.checked),
                "mismatch": result.mismatch,
            },
        )


def _candidates(engine: Engine, driver: RomarrStagingDriver) -> list[Candidate]:
    """Registry manda si declara esta fuente; si no, el driver recordó `manual`."""
    try:
        engine.entry(SOURCE_ID)
    except SdrlError as exc:
        # UnknownSource (2) es el caso normal con el registry actual: no hay
        # entrada romarr-staging. SourceDisabled (7) y un registry ausente (3)
        # tienen que propagarse: son decisiones de configuración, no defaults.
        if exc.exit_code != EXIT_USAGE:
            raise
        return driver.resolve("")
    return engine.resolve(SOURCE_ID, "")


def ingest(args) -> int:
    library = Path(args.library).expanduser() if args.library else None
    _reject_media_games(library or library_root(), "raíz del corpus", BridgeUsageError)
    driver = RomarrStagingDriver(
        staging_dir=args.staging_dir, dat_path=args.dat, platform=args.platform
    )
    engine = Engine(library=library, registry=args.registry, adapters={SOURCE_ID: driver})
    candidates = _candidates(engine, driver)
    if not candidates:
        raise SourceUnavailable(
            f"'{SOURCE_ID}' no resolvió ningún archivo en {driver.staging_dir}"
        )

    status = EXIT_OK
    for candidate in candidates:
        artifact = engine.acquire(candidate)
        if not artifact.is_verified():
            reason = (artifact.extra or {}).get("mismatch") or "verificación no VERIFIED"
            print(f"RECHAZADO {artifact.title}: {reason}", file=sys.stderr)
            status = EXIT_UNVERIFIED
            continue
        promoted = engine.promote(artifact)
        print(f"promovido {promoted}")
    return status


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Bridge de staging ROMarr → SDRL: verifica por DAT y deja el artefacto en "
            "verified/<platform>/ sin escribir media/games."
        ),
        epilog=(
            "Códigos: 0 ok · 2 uso inválido / raíz bajo media/games · 3 staging, DAT o "
            "archivo ausente · 7 fuente deshabilitada · 8 manifiesto inconsistente · "
            "9 archivo no verificado por el DAT"
        ),
    )
    parser.add_argument(
        "--staging-dir", default=None,
        help=f"directorio de archivos staged (default {DEFAULT_STAGING_DIR} o {ENV_STAGING_DIR})",
    )
    parser.add_argument("--dat", required=True, help="DAT XML usado por sdrl_dats.verify_file")
    parser.add_argument("--platform", required=True, help="slug de plataforma del reader, ej. psx")
    parser.add_argument("--library", default=None, help="raíz del corpus (default SDRL_ROMS_ROOT o ~/roms)")
    parser.add_argument(
        "--registry", default=None,
        help=f"registry SDRL (default {DEFAULT_REGISTRY}); una entrada '{SOURCE_ID}' aporta procedencia",
    )
    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return ingest(args)
    except SdrlError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return exc.exit_code
    except DatError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return EXIT_MISSING


if __name__ == "__main__":
    sys.exit(main())
