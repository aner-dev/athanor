#!/usr/bin/env python3
"""sdrl_ps1_disc.py — adaptador PS1 por volcado propio (.cue/.bin) verificado con DAT.

Primera fuente de **bytes de juego** del motor (S2): un volcado propio de disco
PS1 que ya está en disco. Este adaptador no descarga nada y no genera BIOS: lee
`.cue` + los archivos que el `.cue` referencia desde directorios declarados, los
copia al destino y verifica cada `.bin` contra un DAT.

Procedencia: `source_type=own_media` y grantor nombrado = el soporte original
(«disco PS1 propio del operador»). Ambos salen del registry; el motor rechaza
cualquier deriva entre lo que declara este adaptador y la entrada del registry.

Configuración (S4):

| Fuente | Contenido |
|---|---|
| `SDRL_PS1_SOURCE_DIRS` | directorios de origen, separados por `:` |
| `SDRL_PS1_DAT` | DAT XML (Redump/No-Intro) para verificar los `.bin` |
| `candidate.payload['source_dirs']` | tiene precedencia sobre el entorno |
| `candidate.payload['dat_path']` | tiene precedencia sobre el entorno |
| `params.dat_path` (registry) | DAT por defecto, si el entorno no declara uno |

Multi-disco (S6): los `.cue` se ordenan por directorio (en el orden declarado) y
por nombre con orden natural dentro de cada directorio (`Disc 2` antes que
`Disc 10`). Con más de un disco se escribe `<título>.m3u` con un `.cue` por
línea, en ese orden, y el artefacto apunta al `.m3u`.

Verificación (S5): `VERIFIED` solo si hay DAT y **todos** los `.bin`
referenciados coinciden en tamaño + CRC32 (y MD5/SHA1 cuando el DAT los trae).
Sin DAT, DAT ilegible, `.bin` sin entrada o cualquier mismatch: `UNVERIFIED`, y
`Engine.promote` lo rechaza.

Límite conocido: el `Engine` mergeado admite **un** archivo por `acquire`
(`rom-acquire.py add`), así que el artefacto apunta al punto de entrada del set
(`.m3u` multi-disco, `.cue` a disco único) y el set completo queda declarado en
`Artifact.extra['files']`; la admisión multi-archivo pertenece al motor.
"""
from __future__ import annotations

import json
import os
import re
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

SOURCE_ID = "ps1-own-media"
SOURCE_TYPE = "own_media"
GRANTOR = "disco PS1 propio del operador"
PLATFORM = "psx"
DEFAULT_TITLE = "PS1 own media"
ENV_SOURCE_DIRS = "SDRL_PS1_SOURCE_DIRS"
ENV_DAT = "SDRL_PS1_DAT"
CUE_SUFFIX = ".cue"
BIN_SUFFIX = ".bin"
M3U_SUFFIX = ".m3u"
ENV_PATH_SEPARATOR = ":"

CUE_FILE_RE = re.compile(r"(?im)^(?P<lead>\s*FILE\s+)(?:\"(?P<quoted>[^\"]+)\"|(?P<bare>\S+))")
_UNSAFE_TITLE_RE = re.compile(r"[\\/:*?\"<>|\x00-\x1f]+")
_SPACE_RE = re.compile(r"\s+")


@dataclass(frozen=True)
class Disc:
    """Un `.cue` con sus pistas: (nombre tal como lo referencia el cue, archivo)."""

    index: int
    cue: Path
    tracks: tuple[tuple[str, Path], ...]

    @property
    def bins(self) -> tuple[Path, ...]:
        return tuple(path for _, path in self.tracks if path.suffix.lower() == BIN_SUFFIX)


@dataclass(frozen=True)
class StagedDisc:
    """Nombres definitivos de un disco dentro del destino."""

    disc: Disc
    cue_name: str
    tracks: tuple[tuple[str, Path, str], ...]  # (referencia del cue, origen, nombre destino)


def source_dirs_from_env() -> list[Path]:
    """Directorios de origen declarados en el entorno (separados por `:`)."""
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


def natural_key(name: str) -> tuple:
    """Orden de disco como lo lee un humano: `Disc 2` antes que `Disc 10`."""
    return tuple(
        (0, int(part)) if part.isdigit() else (1, part.lower())
        for part in re.split(r"(\d+)", name)
    )


def cue_references(cue: Path) -> list[str]:
    """Nombres de archivo que el `.cue` referencia en sus líneas `FILE`."""
    references: list[str] = []
    for match in CUE_FILE_RE.finditer(cue.read_text(encoding="utf-8", errors="replace")):
        name = match.group("quoted") or match.group("bare")
        if name not in references:
            references.append(name)
    return references


def sanitize_title(title: str | None) -> str:
    cleaned = _SPACE_RE.sub(" ", _UNSAFE_TITLE_RE.sub("-", (title or "").strip())).strip(" .")
    return cleaned or DEFAULT_TITLE


def resolve_track(name: str, cue: Path, dirs: list[Path]) -> Path:
    """Busca el archivo referenciado: al lado del cue y luego en los directorios."""
    candidates = [cue.parent / name] + [directory / name for directory in dirs]
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    raise SourceUnavailable(
        f"el .cue {cue} referencia '{name}' y no está ni al lado ni en los directorios "
        f"declarados ({ENV_SOURCE_DIRS})"
    )


def discover_discs(dirs: list[Path]) -> list[Disc]:
    """Discos disponibles, en orden de directorio declarado y orden natural."""
    discs: list[Disc] = []
    for directory in dirs:
        if not directory.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de origen PS1: {directory} ({ENV_SOURCE_DIRS})"
            )
        cues = sorted(
            (path for path in directory.iterdir() if path.is_file() and path.suffix.lower() == CUE_SUFFIX),
            key=lambda path: natural_key(path.name),
        )
        for cue in cues:
            references = cue_references(cue)
            if not references:
                raise SourceUnavailable(
                    f"el .cue {cue} no referencia ningún archivo (sin líneas FILE): no hay bytes que traer"
                )
            tracks = tuple((name, resolve_track(name, cue, dirs)) for name in references)
            discs.append(Disc(index=len(discs) + 1, cue=cue, tracks=tracks))
    if not discs:
        raise SourceUnavailable(
            f"no hay ningún {CUE_SUFFIX} en los directorios declarados ({ENV_SOURCE_DIRS}): "
            "este adaptador no descarga nada"
        )
    return discs


def _unique_name(name: str, taken: set[str]) -> str:
    """`name` tal cual, o con sufijo `-N` antes de la extensión si ya está tomado."""
    if name not in taken:
        return name
    stem, suffix = os.path.splitext(name)
    index = 2
    while f"{stem}-{index}{suffix}" in taken:
        index += 1
    return f"{stem}-{index}{suffix}"


def plan_names(discs: list[Disc]) -> list[StagedDisc]:
    """Nombres de destino sin colisiones, preservando el orden de discos.

    Un disco cuyos nombres ya están tomados (por otro disco del set o por sí
    mismo) recibe el prefijo `dN-` en **todos** sus archivos. Si aún quedan dos
    referencias al mismo nombre (dos `FILE` en subdirectorios distintos, por
    ejemplo), la segunda recibe un sufijo `-2` antes de la extensión. El `.cue`
    se reescribe para seguir apuntando a los nombres definitivos.
    """
    taken: set[str] = set()
    staged: list[StagedDisc] = []
    for disc in discs:
        names = [disc.cue.name] + [path.name for _, path in disc.tracks]
        collides = len(set(names)) != len(names) or any(name in taken for name in names)
        prefix = f"d{disc.index}-" if collides else ""
        cue_name = _unique_name(prefix + disc.cue.name, taken)
        taken.add(cue_name)
        tracks: list[tuple[str, Path, str]] = []
        for reference, path in disc.tracks:
            name = _unique_name(prefix + path.name, taken)
            taken.add(name)
            tracks.append((reference, path, name))
        staged.append(StagedDisc(disc=disc, cue_name=cue_name, tracks=tuple(tracks)))
    return staged


def rewrite_cue(text: str, mapping: dict[str, str]) -> str:
    """Redirige las líneas `FILE` a los nombres con los que se copiaron."""

    def replace(match: re.Match) -> str:
        name = match.group("quoted") or match.group("bare")
        return f'{match.group("lead")}"{mapping.get(name, name)}"'

    return CUE_FILE_RE.sub(replace, text)


def load_configured_dat(dat_path: Path | None) -> tuple[Dat | None, str | None]:
    """(DAT, motivo de ausencia). Ausente o ilegible no es excepción: es UNVERIFIED."""
    if not dat_path:
        return None, f"sin DAT: definí {ENV_DAT} o params.dat_path en el registry"
    try:
        return load_dat(dat_path), None
    except DatError as exc:
        return None, str(exc)


class PS1DiscDriver(SourceDriver):
    """Volcado propio de discos PS1, verificado contra DAT. Nunca descarga."""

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
        dat_path = _as_path(candidate.payload.get("dat_path")) or dat_path_from_env() or registry_dat_path()
        dat, dat_error = load_configured_dat(dat_path)

        staged = plan_names(discs)
        destination.mkdir(parents=True, exist_ok=True)
        for disc in staged:
            cue_text = disc.disc.cue.read_text(encoding="utf-8", errors="replace")
            mapping = {
                reference: name for reference, path, name in disc.tracks if reference != name
            }
            for _, source, name in disc.tracks:
                _copy(source, destination / name)
            (destination / disc.cue_name).write_text(
                rewrite_cue(cue_text, mapping) if mapping else cue_text, encoding="utf-8"
            )

        m3u_name = None
        if len(staged) > 1:
            m3u_name = f"{sanitize_title(candidate.title)}{M3U_SUFFIX}"
            lines = [disc.cue_name for disc in staged]
            (destination / m3u_name).write_text("\n".join(lines) + "\n", encoding="utf-8")

        verified, unverified = _verify_bins(discs, dat)
        verification = VERIFIED if dat is not None and verified and not unverified else UNVERIFIED

        primary_name = m3u_name or staged[0].cue_name
        primary = destination / primary_name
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
                "files": _file_names(staged),
                "discs": [
                    {
                        "index": disc.disc.index,
                        "cue": disc.cue_name,
                        "tracks": [name for _, _, name in disc.tracks],
                        "source": str(disc.disc.cue),
                    }
                    for disc in staged
                ],
                "m3u": m3u_name,
                "source_dirs": [str(directory) for directory in dirs],
                "dat": str(dat.path) if dat else (str(dat_path) if dat_path else None),
                "dat_error": dat_error,
                "verified_bins": verified,
                "unverified_bins": unverified,
            },
        )


def _verify_bins(discs: list[Disc], dat: Dat | None) -> tuple[list[str], list[str]]:
    """Nombres de `.bin` que coinciden y que no, contra el DAT."""
    if dat is None:
        return [], []
    verified: list[str] = []
    unverified: list[str] = []
    for disc in discs:
        for path in disc.bins:
            result = verify_file(path, dat)
            (verified if result.ok else unverified).append(path.name)
    return verified, unverified


def _copy(source: Path, destination: Path) -> None:
    temporary = destination.with_name(destination.name + ".sdrl-tmp")
    shutil.copy2(source, temporary)
    os.replace(temporary, destination)


def _file_names(staged: list[StagedDisc]) -> list[str]:
    names: list[str] = []
    for disc in staged:
        names.append(disc.cue_name)
        names.extend(name for _, _, name in disc.tracks)
    return names


def _as_path(value) -> Path | None:
    return Path(str(value)).expanduser() if value else None


def _as_paths(value) -> list[Path]:
    if not value:
        return []
    return [Path(str(part)).expanduser() for part in value]
