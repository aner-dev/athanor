#!/usr/bin/env python3
"""sdrl_n64_cart.py — adaptador N64 por volcado propio de cartucho, normalizado a `.z64`.

Segunda fuente de **bytes de juego** del motor (S2). Un cartucho N64 no tiene
BIOS ni firmware: el problema propio de la plataforma es el **byte-order** del
volcado. Este adaptador lee volcados que ya están en disco (`.z64`, `.v64`,
`.n64`), detecta el orden por el magic del encabezado, normaliza todo a
big-endian `.z64` y recién entonces verifica contra un DAT. No descarga nada.

Procedencia: `source_type=own_media` y grantor nombrado = el cartucho original
(«cartucho N64 propio del operador»). Ambos salen del registry; el motor rechaza
cualquier deriva entre lo que declara este adaptador y la entrada del registry.

Byte-order (S5) — el magic son los primeros 4 bytes del volcado:

| Orden | Magic             | Extensión | Normalización                   |
|-------|-------------------|-----------|---------------------------------|
| z64   | `80 37 12 40`     | `.z64`    | identidad (ya es big-endian)    |
| v64   | `37 80 40 12`     | `.v64`    | pares de bytes invertidos       |
| n64   | `40 12 37 80`     | `.n64`    | palabras de 32 bits invertidas  |

Cualquier otro encabezado se **rechaza** (`SourceUnavailable`): este adaptador no
adivina el orden de bytes. La extensión no manda; el magic sí.

Configuración (S4):

| Fuente | Contenido |
|---|---|
| `SDRL_N64_SOURCE_DIRS` | directorios de volcados, separados por `:` |
| `SDRL_N64_DAT` | DAT XML No-Intro (BigEndian) para verificar los `.z64` |
| `candidate.payload['source_dirs']` | tiene precedencia sobre el entorno |
| `candidate.payload['dat_path']` | tiene precedencia sobre el entorno |
| `params.dat_path` (registry) | DAT por defecto, si el entorno no declara uno |

Multi-cartucho: los volcados se ordenan por directorio (en el orden declarado) y
por nombre con orden natural dentro de cada directorio (`Cart 2` antes que
`Cart 10`). Todos los nombres de destino terminan en `.z64`; una colisión
posterior a la normalización se resuelve con el prefijo `cN-` en ese archivo.

Verificación (S5): el DAT BigEndian es la identidad, así que se verifica el
archivo **ya normalizado**. `VERIFIED` solo si hay DAT y **todos** los volcados
coinciden en tamaño + CRC32 (y MD5/SHA1 cuando el DAT los trae). Sin DAT, DAT
ilegible, ROM sin entrada o cualquier mismatch: `UNVERIFIED`, y `Engine.promote`
lo rechaza.

Límite conocido: el `Engine` mergeado admite **un** archivo por `acquire`
(`rom-acquire.py add`), así que el artefacto apunta al primer cartucho del set y
el set completo —con el orden preservado— queda declarado en
`Artifact.extra['files']` y `Artifact.extra['carts']`; la admisión multi-archivo
pertenece al motor.
"""
from __future__ import annotations

import json
import os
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

SOURCE_ID = "n64-own-cart"
SOURCE_TYPE = "own_media"
GRANTOR = "cartucho N64 propio del operador"
PLATFORM = "n64"
DEFAULT_TITLE = "N64 own cart"
ENV_SOURCE_DIRS = "SDRL_N64_SOURCE_DIRS"
ENV_DAT = "SDRL_N64_DAT"
ENV_PATH_SEPARATOR = ":"

CANONICAL_ORDER = "z64"
CANONICAL_SUFFIX = ".z64"
MAGIC_LENGTH = 4
# Magic por orden de byte: el primero es el canónico (big-endian).
MAGIC = {
    "z64": bytes([0x80, 0x37, 0x12, 0x40]),
    "v64": bytes([0x37, 0x80, 0x40, 0x12]),
    "n64": bytes([0x40, 0x12, 0x37, 0x80]),
}
ROM_SUFFIXES = frozenset({".z64", ".v64", ".n64"})
WORD = 4


@dataclass(frozen=True)
class Cart:
    """Un volcado de cartucho con su orden de byte detectado y su nombre destino."""

    index: int
    source: Path
    byte_order: str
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


def detect_byte_order(head: bytes) -> str:
    """Orden de byte según el magic del encabezado; desconocido es un rechazo."""
    for order, magic in MAGIC.items():
        if head.startswith(magic):
            return order
    observed = head[:MAGIC_LENGTH].hex(" ") or "vacío"
    expected = ", ".join(f"{order} {magic.hex(' ')}" for order, magic in MAGIC.items())
    raise SourceUnavailable(
        f"byte-order desconocido (magic {observed}): se esperaba {expected}. "
        "Este adaptador normaliza a .z64 pero no adivina el orden de bytes"
    )


def byte_order_of(path: Path) -> str:
    """Orden de byte de un volcado en disco, con el archivo en el mensaje."""
    try:
        with Path(path).open("rb") as handle:
            head = handle.read(MAGIC_LENGTH)
    except OSError as exc:
        raise SourceUnavailable(f"no se puede leer el volcado {path}: {exc}") from exc
    try:
        return detect_byte_order(head)
    except SourceUnavailable as exc:
        raise SourceUnavailable(f"{path}: {exc}") from exc


def normalize_bytes(data: bytes, byte_order: str) -> bytes:
    """Lleva un volcado al orden canónico big-endian (`z64`)."""
    if byte_order == CANONICAL_ORDER:
        return data
    if byte_order == "v64":
        return _swap_units(data, 2)
    if byte_order == "n64":
        return _swap_units(data, WORD)
    raise SourceUnavailable(
        f"byte-order '{byte_order}' no normalizable: se esperaba {'/'.join(MAGIC)}"
    )


def _swap_units(data: bytes, width: int) -> bytes:
    """Invierte el orden de los bytes dentro de cada unidad de `width` bytes."""
    whole = len(data) - (len(data) % width)
    body = bytearray(data[:whole])
    for offset in range(width):
        body[offset::width] = data[width - 1 - offset : whole : width]
    return bytes(body) + data[whole:]


def discover_carts(dirs: list[Path]) -> list[Cart]:
    """Volcados disponibles, en orden de directorio declarado y orden natural."""
    carts: list[Cart] = []
    taken: set[str] = set()
    for directory in dirs:
        if not directory.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de volcados N64: {directory} ({ENV_SOURCE_DIRS})"
            )
        roms = sorted(
            (
                path
                for path in directory.iterdir()
                if path.is_file() and path.suffix.lower() in ROM_SUFFIXES
            ),
            key=lambda path: natural_key(path.name),
        )
        for rom in roms:
            index = len(carts) + 1
            name = rom.stem + CANONICAL_SUFFIX
            if name in taken:
                name = f"c{index}-{name}"
            taken.add(name)
            carts.append(
                Cart(index=index, source=rom, byte_order=byte_order_of(rom), name=name)
            )
    if not carts:
        raise SourceUnavailable(
            f"no hay ningún volcado {'/'.join(sorted(ROM_SUFFIXES))} en los directorios "
            f"declarados ({ENV_SOURCE_DIRS}): este adaptador no descarga nada"
        )
    return carts


def load_configured_dat(dat_path: Path | None) -> tuple[Dat | None, str | None]:
    """(DAT, motivo de ausencia). Ausente o ilegible no es excepción: es UNVERIFIED."""
    if not dat_path:
        return None, f"sin DAT: definí {ENV_DAT} o params.dat_path en el registry"
    try:
        return load_dat(dat_path), None
    except DatError as exc:
        return None, str(exc)


class N64CartDriver(SourceDriver):
    """Volcados propios de cartucho N64 normalizados a `.z64` y verificados por DAT."""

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
        carts = discover_carts(dirs)
        dat_path = (
            _as_path(candidate.payload.get("dat_path")) or dat_path_from_env() or registry_dat_path()
        )
        dat, dat_error = load_configured_dat(dat_path)

        destination.mkdir(parents=True, exist_ok=True)
        for cart in carts:
            _write_normalized(cart, destination / cart.name)

        verified, unverified = _verify_roms(carts, destination, dat)
        verification = VERIFIED if dat is not None and verified and not unverified else UNVERIFIED

        primary = destination / carts[0].name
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
                "files": [cart.name for cart in carts],
                "carts": [
                    {
                        "index": cart.index,
                        "name": cart.name,
                        "source": str(cart.source),
                        "byte_order": cart.byte_order,
                        "size": cart.source.stat().st_size,
                    }
                    for cart in carts
                ],
                "byte_order": CANONICAL_ORDER,
                "source_dirs": [str(directory) for directory in dirs],
                "dat": str(dat.path) if dat else (str(dat_path) if dat_path else None),
                "dat_error": dat_error,
                "verified_roms": verified,
                "unverified_roms": unverified,
            },
        )


def _write_normalized(cart: Cart, destination: Path) -> None:
    """Escribe el volcado normalizado a big-endian, sin dejar temporales."""
    data = cart.source.read_bytes()
    normalized = normalize_bytes(data, cart.byte_order)
    temporary = destination.with_name(destination.name + ".sdrl-tmp")
    temporary.write_bytes(normalized)
    os.replace(temporary, destination)


def _verify_roms(carts: list[Cart], destination: Path, dat: Dat | None) -> tuple[list[str], list[str]]:
    """Nombres normalizados que coinciden y que no, contra el DAT."""
    if dat is None:
        return [], []
    verified: list[str] = []
    unverified: list[str] = []
    for cart in carts:
        result = verify_file(destination / cart.name, dat)
        (verified if result.ok else unverified).append(cart.name)
    return verified, unverified


def _as_path(value) -> Path | None:
    return Path(str(value)).expanduser() if value else None


def _as_paths(value) -> list[Path]:
    if not value:
        return []
    return [Path(str(part)).expanduser() for part in value]
