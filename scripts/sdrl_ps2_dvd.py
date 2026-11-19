#!/usr/bin/env python3
"""sdrl_ps2_dvd.py — adaptador PS2 por volcado propio de DVD (`.iso` 2048) verificado con DAT.

Tercera fuente de **bytes de juego** del motor (S2). Un DVD de PS2 no tiene BIOS
que traer: el problema propio de la plataforma es la **geometría del volcado**.
Un DVD-ROM lee sectores de 2048 bytes, así que la única forma que este adaptador
acepta es `.iso` con tamaño múltiplo de 2048; un volcado crudo de 2352 bytes por
sector (`.bin`/`.cue` o cualquier imagen re-sectorizada) se **rechaza** en vez de
adivinarse o convertirse. No descarga nada y no genera BIOS.

Procedencia: `source_type=own_media` y grantor nombrado = el DVD original
(«DVD PS2 propio del operador»). Ambos salen del registry; el motor rechaza
cualquier deriva entre lo que declara este adaptador y la entrada del registry.

Geometría (S5) — la extensión y el tamaño deciden, no una heurística:

| Entrada        | Veredicto                                                        |
|----------------|------------------------------------------------------------------|
| `.iso` 2048    | aceptada: se copia y se verifica contra el DAT                   |
| `.iso` 2352    | rechazada: `size % 2048 != 0`, se pide un ISO DVD 2048           |
| `.bin` / `.cue`| rechazadas: pistas crudas de 2352; este adaptador no re-sectoriza |
| `.img` / `.mdf`| rechazadas: imagen cruda, presuntamente 2352                     |

Configuración (S4):

| Fuente | Contenido |
|---|---|
| `SDRL_PS2_SOURCE_DIRS` | directorios de volcados, separados por `:` |
| `SDRL_PS2_DAT` | DAT XML Redump de PS2 para verificar los `.iso` |
| `candidate.payload['source_dirs']` | tiene precedencia sobre el entorno |
| `candidate.payload['dat_path']` | tiene precedencia sobre el entorno |
| `params.dat_path` (registry) | DAT por defecto, si el entorno no declara uno |

Multi-disco (S6): los `.iso` se ordenan por directorio (en el orden declarado) y
por nombre con orden natural dentro de cada directorio (`Disc 2` antes que
`Disc 10`). Con más de un disco se escribe `<título>.m3u` con un `.iso` por
línea, en ese orden, y el artefacto apunta al `.m3u`.

Verificación (S5): `VERIFIED` solo si hay DAT y **todos** los `.iso` coinciden en
tamaño exacto + CRC32 (y MD5/SHA1 cuando el DAT los declara). Sin DAT, DAT
ilegible, ISO sin entrada o cualquier mismatch: `UNVERIFIED`, y `Engine.promote`
lo rechaza. La conversión a CHD ocurre aguas abajo, después de esta verificación.

Límite conocido: el `Engine` mergeado admite **un** archivo por `acquire`
(`rom-acquire.py add`), así que el artefacto apunta al punto de entrada del set
(`.m3u` multi-disco, `.iso` a disco único) y el set completo queda declarado en
`Artifact.extra['files']`; la admisión multi-archivo pertenece al motor.
"""
from __future__ import annotations

import json
import os
import shutil
import sys
from dataclasses import dataclass
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from sdrl import (  # noqa: E402
    DEFAULT_REGISTRY,
    KIND_GAME,
    UNVERIFIED,
    VERIFIED,
    Artifact,
    Candidate,
    SourceDriver,
    SourceUnavailable,
    sha256_file,
)
from sdrl_dats import Dat, DatError, load_dat, verify_file  # noqa: E402
from sdrl_ps1_disc import natural_key, sanitize_title  # noqa: E402

SOURCE_ID = "ps2-own-media"
SOURCE_TYPE = "own_media"
GRANTOR = "DVD PS2 propio del operador"
PLATFORM = "ps2"
DEFAULT_TITLE = "PS2 own media"
ENV_SOURCE_DIRS = "SDRL_PS2_SOURCE_DIRS"
ENV_DAT = "SDRL_PS2_DAT"
ENV_PATH_SEPARATOR = ":"

ISO_SUFFIX = ".iso"
M3U_SUFFIX = ".m3u"
SECTOR_SIZE = 2048
# Formatos que no son un ISO DVD 2048 y no se pueden verificar sin convertirlos.
REJECTED_SUFFIXES = {
    ".bin": "pista cruda de 2352 bytes por sector",
    ".cue": "cue sheet de pistas de 2352 bytes por sector",
    ".img": "imagen cruda, probablemente de 2352 bytes por sector",
    ".mdf": "imagen cruda, probablemente de 2352 bytes por sector",
    ".nrg": "contenedor crudo propietario, sin forma de probar el ISO 2048 original",
}


@dataclass(frozen=True)
class Iso:
    """Un `.iso` de DVD con su nombre destino dentro del set."""

    index: int
    source: Path
    name: str


def source_dirs_from_env() -> list[Path]:
    """Directorios de volcados declarados en el entorno (separados por `:`)."""
    raw = os.environ.get(ENV_SOURCE_DIRS, "")
    return [Path(part).expanduser() for part in raw.split(ENV_PATH_SEPARATOR) if part.strip()]


def dat_path_from_env() -> Path | None:
    raw = os.environ.get(ENV_DAT)
    return Path(raw).expanduser() if raw and raw.strip() else None


def registry_dat_path(registry=None) -> Path | None:
    """`params.dat_path` de la entrada de esta fuente en el registry, si existe."""
    path = Path(registry).expanduser() if registry else Path(DEFAULT_REGISTRY)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    for entry in data.get("sources", []):
        if entry.get("id") != SOURCE_ID:
            continue
        value = (entry.get("params") or {}).get("dat_path")
        return Path(str(value)).expanduser() if value else None
    return None


def check_sector_alignment(path: Path) -> None:
    """Fail-closed: sólo un ISO DVD 2048 puede matchear el DAT (S5)."""
    try:
        size = Path(path).stat().st_size
    except OSError as exc:
        raise SourceUnavailable(f"no se puede leer el volcado {path}: {exc}") from exc
    if size % SECTOR_SIZE:
        raise SourceUnavailable(
            f"{path}: tamaño {size} no es múltiplo de {SECTOR_SIZE} bytes por sector. "
            "Una imagen de 2352 bytes por sector (CD/re-sectorizada) no puede matchear el DAT "
            "de un DVD PS2 y este adaptador no re-sectoriza ni convierte: exportá un ISO 2048"
        )


def reject_unsupported(path: Path) -> None:
    """Rechaza explícitamente los formatos que no son ISO DVD 2048."""
    kind = REJECTED_SUFFIXES.get(path.suffix.lower())
    if kind is None:
        return
    raise SourceUnavailable(
        f"{path} no es un ISO DVD de {SECTOR_SIZE} bytes por sector (observado: {kind}): "
        f"este adaptador sólo acepta {ISO_SUFFIX} 2048 (S5) y no re-sectoriza, no convierte "
        "y no descarga nada"
    )


def discover_isos(dirs: list[Path]) -> list[Iso]:
    """Volcados disponibles, en orden de directorio declarado y orden natural."""
    isos: list[Iso] = []
    taken: set[str] = set()
    for directory in dirs:
        if not directory.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de volcados PS2: {directory} ({ENV_SOURCE_DIRS})"
            )
        for path in sorted(
            (item for item in directory.iterdir() if item.is_file()),
            key=lambda item: natural_key(item.name),
        ):
            reject_unsupported(path)
            if path.suffix.lower() != ISO_SUFFIX:
                continue
            check_sector_alignment(path)
            index = len(isos) + 1
            name = path.name
            if name in taken:
                name = f"d{index}-{name}"
            taken.add(name)
            isos.append(Iso(index=index, source=path, name=name))
    if not isos:
        raise SourceUnavailable(
            f"no hay ningún {ISO_SUFFIX} 2048 en los directorios declarados ({ENV_SOURCE_DIRS}): "
            "este adaptador no descarga nada ni genera BIOS"
        )
    return isos


def load_configured_dat(dat_path: Path | None) -> tuple[Dat | None, str | None]:
    """(DAT, motivo de ausencia). Ausente o ilegible no es excepción: es UNVERIFIED."""
    if not dat_path:
        return None, f"sin DAT: definí {ENV_DAT} o params.dat_path en el registry"
    try:
        return load_dat(dat_path), None
    except DatError as exc:
        return None, str(exc)


class PS2DvdDriver(SourceDriver):
    """Volcados propios de DVD PS2 en ISO 2048, verificados contra DAT. Nunca descarga."""

    source_id = SOURCE_ID
    kind = KIND_GAME

    def resolve(self, query: str = "") -> list[Candidate]:
        title = (query or "").strip() or DEFAULT_TITLE
        dat_path = dat_path_from_env() or registry_dat_path()
        return [
            Candidate(
                source_id=SOURCE_ID,
                title=title,
                platform=PLATFORM,
                source_type=SOURCE_TYPE,
                grantor=GRANTOR,
                kind=KIND_GAME,
                payload={
                    "source_dirs": [str(path) for path in source_dirs_from_env()],
                    "dat_path": str(dat_path) if dat_path else None,
                },
            )
        ]

    def fetch(self, candidate: Candidate, destination) -> Artifact:
        destination = Path(destination).expanduser()
        dirs = _as_paths(candidate.payload.get("source_dirs")) or source_dirs_from_env()
        if not dirs:
            raise SourceUnavailable(
                f"sin directorios de origen: definí {ENV_SOURCE_DIRS} (separados por ':') "
                "o candidate.payload['source_dirs']. Este adaptador no descarga nada"
            )
        isos = discover_isos(dirs)
        dat_path = (
            _as_path(candidate.payload.get("dat_path")) or dat_path_from_env() or registry_dat_path()
        )
        dat, dat_error = load_configured_dat(dat_path)

        destination.mkdir(parents=True, exist_ok=True)
        for iso in isos:
            _copy(iso.source, destination / iso.name)

        m3u_name = None
        if len(isos) > 1:
            m3u_name = f"{sanitize_title(candidate.title)}{M3U_SUFFIX}"
            lines = [iso.name for iso in isos]
            (destination / m3u_name).write_text("\n".join(lines) + "\n", encoding="utf-8")

        verified, unverified = _verify_isos(isos, destination, dat)
        verification = VERIFIED if dat is not None and verified and not unverified else UNVERIFIED

        primary = destination / (m3u_name or isos[0].name)
        files = [iso.name for iso in isos] + ([m3u_name] if m3u_name else [])
        return Artifact(
            source_id=candidate.source_id or SOURCE_ID,
            title=candidate.title,
            platform=candidate.platform or PLATFORM,
            path=primary,
            sha256=sha256_file(primary),
            size=primary.stat().st_size,
            verification=verification,
            source_type=candidate.source_type or SOURCE_TYPE,
            grantor=candidate.grantor or GRANTOR,
            kind=KIND_GAME,
            origin=", ".join(str(directory) for directory in dirs),
            extra={
                "files": files,
                "discs": [
                    {
                        "index": iso.index,
                        "name": iso.name,
                        "source": str(iso.source),
                        "size": iso.source.stat().st_size,
                    }
                    for iso in isos
                ],
                "sector_size": SECTOR_SIZE,
                "m3u": m3u_name,
                "source_dirs": [str(directory) for directory in dirs],
                "dat": str(dat.path) if dat else (str(dat_path) if dat_path else None),
                "dat_error": dat_error,
                "verified_discs": verified,
                "unverified_discs": unverified,
            },
        )


def _verify_isos(isos: list[Iso], destination: Path, dat: Dat | None) -> tuple[list[str], list[str]]:
    """Nombres que coinciden y que no, contra el DAT (tamaño + CRC32 + MD5/SHA1 declarados)."""
    if dat is None:
        return [], []
    verified: list[str] = []
    unverified: list[str] = []
    for iso in isos:
        result = verify_file(destination / iso.name, dat)
        (verified if result.ok else unverified).append(iso.name)
    return verified, unverified


def _copy(source: Path, destination: Path) -> None:
    temporary = destination.with_name(destination.name + ".sdrl-tmp")
    shutil.copy2(source, temporary)
    os.replace(temporary, destination)


def _as_path(value) -> Path | None:
    return Path(str(value)).expanduser() if value else None


def _as_paths(value) -> list[Path]:
    if not value:
        return []
    return [Path(str(part)).expanduser() for part in value]
