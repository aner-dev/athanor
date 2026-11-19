#!/usr/bin/env python3
"""sdrl_gc_disc.py — adaptador GameCube por volcado propio de disco, verificado antes de RVZ.

Cuarto origen de **bytes de juego** del motor (S2). Un disco de GameCube no tiene
BIOS que traer: lo que la plataforma exige es que la verificación ocurra sobre el
**ISO 1:1** que produce CleanRip, no sobre un RVZ. Un RVZ/Dolphin es una
conversión reversible *aguas abajo*: si la identidad se midiera ahí, el DAT de
Redump —que declara el ISO— ya no aplicaría. Así que este adaptador copia
`.iso`, verifica contra el DAT y **termina ahí**: no convierte, no comprime, no
descarga y no genera BIOS (S5/S7).

Procedencia: `source_type=own_media` y grantor nombrado = el disco original
(«disco GameCube propio del operador»). Ambos salen del registry; el motor
rechaza cualquier deriva entre lo que declara este adaptador y su entrada.

Formatos (S5) — lo que se acepta y lo que se rechaza:

| Entrada            | Veredicto                                                    |
|--------------------|--------------------------------------------------------------|
| `.iso`             | aceptado: se copia y se verifica contra el DAT               |
| `.bca`             | sidecar: se conserva junto al ISO, no participa del DAT      |
| `.rvz`/`.gcz`/`.wia`/`.ciso` | rechazados: la identidad del DAT vive en el ISO     |

Configuración (S4):

| Fuente | Contenido |
|---|---|
| `SDRL_GC_SOURCE_DIRS` | directorios de volcados (`:`), leídos en el orden declarado |
| `SDRL_GC_DAT` | DAT XML Redump de GameCube para verificar los `.iso` |
| `candidate.payload['source_dirs']` | tiene precedencia sobre el entorno |
| `candidate.payload['dat_path']` | tiene precedencia sobre el entorno |
| `params.dat_path` (registry) | DAT por defecto, si el entorno no declara uno |

Multi-disco (S6): los `.iso` se ordenan por directorio (en el orden declarado) y
por nombre con orden natural dentro de cada directorio (`Disc 2` antes que
`Disc 10`). Con más de un disco se escribe `<título>.m3u` con un `.iso` por
línea, en ese orden, y el artefacto apunta al `.m3u`. Un `.bca` **no** es una
entrada de disco y nunca aparece en el `.m3u`.

Verificación (S5): `VERIFIED` solo si hay DAT y **todos** los `.iso` coinciden en
tamaño exacto + CRC32 (y MD5/SHA1 cuando el DAT los declara). Sin DAT, DAT
ilegible, ISO sin entrada o cualquier mismatch: `UNVERIFIED`, y `Engine.promote`
lo rechaza. El `.bca` se conserva pero no altera el veredicto.

Límite conocido: el `Engine` mergeado admite **un** archivo por `acquire`
(`rom-acquire.py add`), así que el artefacto apunta al punto de entrada del set
(`.m3u` multi-disco, `.iso` a disco único) y el set completo —ISOs, sidecars
`.bca` y `.m3u`— queda declarado en `Artifact.extra['files']`; la admisión
multi-archivo pertenece al motor.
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

SOURCE_ID = "gc-own-media"
SOURCE_TYPE = "own_media"
GRANTOR = "disco GameCube propio del operador"
PLATFORM = "gc"
DEFAULT_TITLE = "GameCube own media"
ENV_SOURCE_DIRS = "SDRL_GC_SOURCE_DIRS"
ENV_DAT = "SDRL_GC_DAT"
ENV_PATH_SEPARATOR = ":"

ISO_SUFFIX = ".iso"
BCA_SUFFIX = ".bca"
M3U_SUFFIX = ".m3u"
# Formatos que ya son una conversión: el DAT de GameCube declara el ISO 1:1.
REJECTED_SUFFIXES = {
    ".rvz": "conversión RVZ de Dolphin: la identidad del DAT vive en el ISO, no en el RVZ",
    ".gcz": "contenedor comprimido de Dolphin: la identidad del DAT vive en el ISO",
    ".wia": "contenedor comprimido de Dolphin: la identidad del DAT vive en el ISO",
    ".ciso": "ISO comprimido (CISO): no es el volcado 1:1 que declara el DAT",
}


@dataclass(frozen=True)
class Disc:
    """Un `.iso` de GameCube con su destino en el set y su sidecar `.bca`, si existe."""

    index: int
    source: Path
    name: str
    bca_source: Path | None = None
    bca_name: str | None = None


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


def reject_converted(path: Path) -> None:
    """Rechaza los formatos que ya son una conversión del ISO 1:1."""
    kind = REJECTED_SUFFIXES.get(path.suffix.lower())
    if kind is None:
        return
    raise SourceUnavailable(
        f"{path} no es el volcado 1:1 {ISO_SUFFIX} que verifica el DAT (observado: {kind}): "
        "este adaptador sólo acepta el ISO de CleanRip, no convierte a RVZ, no descarga "
        "y no genera BIOS"
    )


def discover_discs(dirs: list[Path]) -> list[Disc]:
    """Discos disponibles, en orden de directorio declarado y orden natural."""
    discs: list[Disc] = []
    taken: set[str] = set()
    for directory in dirs:
        if not directory.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de volcados GameCube: {directory} ({ENV_SOURCE_DIRS})"
            )
        for path in sorted(
            (item for item in directory.iterdir() if item.is_file()),
            key=lambda item: natural_key(item.name),
        ):
            reject_converted(path)
            if path.suffix.lower() != ISO_SUFFIX:
                continue
            index = len(discs) + 1
            prefix = ""
            name = path.name
            if name in taken:
                prefix = f"d{index}-"
                name = f"{prefix}{name}"
            taken.add(name)
            sidecar = path.with_suffix(BCA_SUFFIX)
            bca_source = sidecar if sidecar.is_file() else None
            bca_name = f"{prefix}{sidecar.name}" if bca_source else None
            if bca_name:
                taken.add(bca_name)
            discs.append(
                Disc(
                    index=index,
                    source=path,
                    name=name,
                    bca_source=bca_source,
                    bca_name=bca_name,
                )
            )
    if not discs:
        raise SourceUnavailable(
            f"no hay ningún {ISO_SUFFIX} en los directorios declarados ({ENV_SOURCE_DIRS}): "
            "este adaptador sólo lee volcados locales, no descarga nada y no genera BIOS"
        )
    return discs


def load_configured_dat(dat_path: Path | None) -> tuple[Dat | None, str | None]:
    """(DAT, motivo de ausencia). Ausente o ilegible no es excepción: es UNVERIFIED."""
    if not dat_path:
        return None, f"sin DAT: definí {ENV_DAT} o params.dat_path en el registry"
    try:
        return load_dat(dat_path), None
    except DatError as exc:
        return None, str(exc)


class GameCubeDiscDriver(SourceDriver):
    """Volcados propios de disco GameCube en ISO 1:1, verificados contra DAT. Nunca descarga."""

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
        discs = discover_discs(dirs)
        dat_path = (
            _as_path(candidate.payload.get("dat_path")) or dat_path_from_env() or registry_dat_path()
        )
        dat, dat_error = load_configured_dat(dat_path)

        destination.mkdir(parents=True, exist_ok=True)
        for disc in discs:
            _copy(disc.source, destination / disc.name)
            if disc.bca_source is not None and disc.bca_name:
                _copy(disc.bca_source, destination / disc.bca_name)

        m3u_name = None
        if len(discs) > 1:
            m3u_name = f"{sanitize_title(candidate.title)}{M3U_SUFFIX}"
            lines = [disc.name for disc in discs]
            (destination / m3u_name).write_text("\n".join(lines) + "\n", encoding="utf-8")

        verified, unverified = _verify_discs(discs, destination, dat)
        verification = VERIFIED if dat is not None and verified and not unverified else UNVERIFIED

        primary = destination / (m3u_name or discs[0].name)
        files: list[str] = []
        for disc in discs:
            files.append(disc.name)
            if disc.bca_name:
                files.append(disc.bca_name)
        if m3u_name:
            files.append(m3u_name)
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
                        "index": disc.index,
                        "name": disc.name,
                        "source": str(disc.source),
                        "size": disc.source.stat().st_size,
                        "bca": disc.bca_name,
                    }
                    for disc in discs
                ],
                "bca_sidecars": [disc.bca_name for disc in discs if disc.bca_name],
                "m3u": m3u_name,
                "source_dirs": [str(directory) for directory in dirs],
                "dat": str(dat.path) if dat else (str(dat_path) if dat_path else None),
                "dat_error": dat_error,
                "verified_discs": verified,
                "unverified_discs": unverified,
                "rvz_conversion": "aguas abajo: este adaptador no convierte",
            },
        )


def _verify_discs(discs: list[Disc], destination: Path, dat: Dat | None) -> tuple[list[str], list[str]]:
    """Nombres que coinciden y que no, contra el DAT (tamaño + CRC32 + MD5/SHA1 declarados)."""
    if dat is None:
        return [], []
    verified: list[str] = []
    unverified: list[str] = []
    for disc in discs:
        result = verify_file(destination / disc.name, dat)
        (verified if result.ok else unverified).append(disc.name)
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
