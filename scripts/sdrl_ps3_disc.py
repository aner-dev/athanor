#!/usr/bin/env python3
"""sdrl_ps3_disc.py — adaptador PS3 por volcado propio, sólo ISO **ya descifrado**.

Quinto y último origen de **bytes de juego** del motor (S2). Lo propio de PS3 no
es la geometría del volcado ni el byte order: es que el disco está **cifrado** y
la clave de descifrado es un **artefacto separado** que este adaptador no posee,
no lee y no transporta. Por eso el contrato acá es más chico que el de los otros
adaptadores (S3/S5), y es deliberado:

- acepta sólo un `.iso` que ya sea un ISO9660 completo — firma `CD001` en el
  offset `0x8000` (sector 16, el Primary Volume Descriptor);
- si la firma falta, **rechaza** en vez de adivinar: un ISO cifrado no matchea el
  DAT, no bootea y no se descifra acá;
- la clave se **nombra** (`SDRL_PS3_KEY_IDS`, identificadores separados por `:`),
  nunca se lee como bytes: este adaptador no descifra, no hace circumvention y no
  descarga nada.

Procedencia: `source_type=own_media` y grantor nombrado = el disco original
(«disco PS3 propio del operador»). Ambos salen del registry; el motor rechaza
cualquier deriva entre lo que declara este adaptador y su entrada.

Formatos (S5) — lo que se acepta y lo que se rechaza:

| Entrada                  | Veredicto                                                   |
|--------------------------|-------------------------------------------------------------|
| `.iso` con `CD001`@0x8000| aceptado: se copia y se verifica contra el DAT              |
| `.iso` sin la firma      | rechazado: ISO cifrado/crudo; la clave es otro artefacto    |
| carpeta JB (`PS3_GAME/`) | no es un archivo: se ignora, este adaptador no arma ISO     |
| `.dkey` y otros artefactos de clave | ignorados: se nombran, nunca se leen ni se copian |
| `.bin`/`.cue`/`.img`/`.mdf`/`.nrg` | rechazados: no son ISO, y no se convierten         |
| `.3k3y` y otros cifrados | rechazados: contenedor cifrado, no el ISO descifrado        |

Configuración (S4):

| Fuente | Contenido |
|---|---|
| `SDRL_PS3_SOURCE_DIRS` | directorios de volcados (`:`), leídos en el orden declarado |
| `SDRL_PS3_DAT` | DAT XML Redump de PS3 para verificar los `.iso` |
| `SDRL_PS3_KEY_IDS` | identificadores de clave propios (`:`), **sólo nombres** |
| `candidate.payload['source_dirs']` | tiene precedencia sobre el entorno |
| `candidate.payload['dat_path']` | tiene precedencia sobre el entorno |
| `candidate.payload['key_ids']` | tiene precedencia sobre el entorno |
| `params.dat_path` (registry) | DAT por defecto, si el entorno no declara uno |

Multi-disco (S6): los `.iso` se ordenan por directorio (en el orden declarado) y
por nombre con orden natural dentro de cada directorio (`Disc 2` antes que
`Disc 10`). Con más de un disco se escribe `<título>.m3u` con un `.iso` por
línea, en ese orden, y el artefacto apunta al `.m3u`.

Verificación (S5): `VERIFIED` solo si hay DAT y **todos** los `.iso` coinciden en
tamaño exacto + CRC32 (y MD5/SHA1 cuando el DAT los declara). Sin DAT, DAT
ilegible, ISO sin entrada o cualquier mismatch: `UNVERIFIED`, y `Engine.promote`
lo rechaza. El DAT se mide sobre el ISO descifrado: es la única forma que declara
Redump, y por eso descifrar es un paso previo ajeno a este adaptador.

Límite conocido: el `Engine` mergeado admite **un** archivo por `acquire`
(`rom-acquire.py add`), así que el artefacto apunta al punto de entrada del set
(`.m3u` multi-disco, `.iso` a disco único) y el set completo queda declarado en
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
from sdrl_ps1_disc import natural_key, sanitize_title  # noqa: E402

SOURCE_ID = "ps3-own-media"
SOURCE_TYPE = "own_media"
GRANTOR = "disco PS3 propio del operador"
PLATFORM = "ps3"
DEFAULT_TITLE = "PS3 own media"
ENV_SOURCE_DIRS = "SDRL_PS3_SOURCE_DIRS"
ENV_DAT = "SDRL_PS3_DAT"
ENV_KEY_IDS = "SDRL_PS3_KEY_IDS"
ENV_PATH_SEPARATOR = ":"

ISO_SUFFIX = ".iso"
M3U_SUFFIX = ".m3u"
# Firmas de volúmenes: sin esto el `.iso` no es ISO9660 (cifrado, crudo o truncado).
# El descriptor primario de volumen empieza en 0x8000: el estándar pone el byte de
# tipo (0x01) en 0x8000 y la firma `CD001` en 0x8001..0x8005. Se acepta la firma en
# cualquiera de las dos ventanas del descriptor, nunca fuera de él.
ISO9660_PRIMARY_VD_OFFSET = 0x8000
ISO9660_SIGNATURE = b"CD001"
ISO9660_DESCRIPTOR_BYTES = 7
KEY_SEPARATION = (
    "la clave de descifrado de PS3 es un artefacto separado: este adaptador sólo acepta el "
    "ISO ya descifrado, no descifra, no hace circumvention y no descarga nada"
)
# Identificador de clave: un nombre, nunca material. 64 caracteres alcanzan para
# un serial o un alias, y ningún bloque de clave (32 bytes = 256 hex) entra acá.
_KEY_ID_RE = re.compile(r"^[A-Za-z0-9._/-]{1,64}$")
KEY_ID_SHAPE = "1-64 caracteres de [A-Za-z0-9._/-]"
# Formatos que no son el ISO descifrado que verifica el DAT.
REJECTED_SUFFIXES = {
    ".bin": "pista cruda, no un ISO9660",
    ".cue": "cue sheet de pistas crudas, no un ISO9660",
    ".img": "imagen cruda, no un ISO9660",
    ".mdf": "imagen cruda, no un ISO9660",
    ".nrg": "contenedor crudo propietario, no un ISO9660",
    ".3k3y": "contenedor cifrado de PS3: no es el ISO descifrado",
}


@dataclass(frozen=True)
class Iso:
    """Un `.iso` ya descifrado con su nombre destino dentro del set."""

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


def key_ids_from_env() -> list[str]:
    """Identificadores de clave declarados en el entorno (separados por `:`)."""
    raw = os.environ.get(ENV_KEY_IDS, "")
    return [part.strip() for part in raw.split(ENV_PATH_SEPARATOR) if part.strip()]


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


def check_key_id(value) -> str:
    """Valida un identificador de clave **por forma** y jamás devuelve su contenido crudo."""
    name = str(value or "").strip()
    if not name:
        raise SourceUnavailable(
            f"identificador de clave vacío en {ENV_KEY_IDS}: este adaptador registra nombres, "
            f"nunca bytes; {KEY_SEPARATION}"
        )
    if not _KEY_ID_RE.match(name):
        # Nunca se repite el valor: podría ser material de clave y no se loguea.
        raise SourceUnavailable(
            f"un identificador de clave declarado ({ENV_KEY_IDS}) no tiene forma de nombre "
            f"(largo {len(name)}, se esperan {KEY_ID_SHAPE}): este adaptador registra sólo "
            f"nombres, nunca bytes de clave; {KEY_SEPARATION}"
        )
    return name


def key_ids_from(value) -> list[str]:
    """Identificadores validados, sin duplicados, en el orden declarado."""
    if value is None:
        return []
    if isinstance(value, str):
        parts = [part for part in value.split(ENV_PATH_SEPARATOR) if part.strip()]
    else:
        parts = list(value)
    names: list[str] = []
    for part in parts:
        name = check_key_id(part)
        if name not in names:
            names.append(name)
    return names


def check_iso9660_signature(path: Path) -> None:
    """Fail-closed: sin `CD001` en el descriptor de `0x8000` no hay ISO9660 descifrado (S5)."""
    try:
        with Path(path).open("rb") as handle:
            handle.seek(ISO9660_PRIMARY_VD_OFFSET)
            descriptor = handle.read(ISO9660_DESCRIPTOR_BYTES)
    except OSError as exc:
        raise SourceUnavailable(f"no se puede leer el volcado {path}: {exc}") from exc
    signed = (
        descriptor[: len(ISO9660_SIGNATURE)] == ISO9660_SIGNATURE
        or descriptor[1 : 1 + len(ISO9660_SIGNATURE)] == ISO9660_SIGNATURE
    )
    if not signed:
        observed = descriptor.hex() if descriptor else "fin de archivo"
        raise SourceUnavailable(
            f"{path} no es un ISO9660 ya descifrado: falta la firma "
            f"'{ISO9660_SIGNATURE.decode()}' en el offset 0x{ISO9660_PRIMARY_VD_OFFSET:x} "
            f"(observado: {observed}). {KEY_SEPARATION}. Descifrá el volcado fuera de este "
            f"adaptador y nombralo con {ENV_KEY_IDS} (identificadores, nunca bytes)"
        )


def reject_unsupported(path: Path) -> None:
    """Rechaza lo que no es un ISO9660 sin convertirlo ni adivinarlo."""
    kind = REJECTED_SUFFIXES.get(path.suffix.lower())
    if kind is None:
        return
    raise SourceUnavailable(
        f"{path} no es un ISO9660 descifrado (observado: {kind}): este adaptador sólo acepta "
        f"{ISO_SUFFIX} ya descifrado, no convierte, no rearma carpetas JB y no descarga nada. "
        f"{KEY_SEPARATION}"
    )


def discover_isos(dirs: list[Path]) -> list[Iso]:
    """Volcados disponibles, en orden de directorio declarado y orden natural."""
    isos: list[Iso] = []
    taken: set[str] = set()
    for directory in dirs:
        if not directory.is_dir():
            raise SourceUnavailable(
                f"no existe el directorio de volcados PS3: {directory} ({ENV_SOURCE_DIRS})"
            )
        for path in sorted(
            (item for item in directory.iterdir() if item.is_file()),
            key=lambda item: natural_key(item.name),
        ):
            reject_unsupported(path)
            if path.suffix.lower() != ISO_SUFFIX:
                continue
            check_iso9660_signature(path)
            index = len(isos) + 1
            name = path.name
            if name in taken:
                name = f"d{index}-{name}"
            taken.add(name)
            isos.append(Iso(index=index, source=path, name=name))
    if not isos:
        raise SourceUnavailable(
            f"no hay ningún {ISO_SUFFIX} en los directorios declarados ({ENV_SOURCE_DIRS}): "
            "este adaptador sólo lee volcados locales ya descifrados, no descarga nada y no "
            f"descifra. {KEY_SEPARATION}"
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


class PS3DiscDriver(SourceDriver):
    """Volcados propios de PS3 en ISO ya descifrado, verificados contra DAT. Nunca descifra."""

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
                    "key_ids": key_ids_from(key_ids_from_env()),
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
        key_ids = key_ids_from(candidate.payload.get("key_ids"))
        if not key_ids:
            key_ids = key_ids_from(key_ids_from_env())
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
                "m3u": m3u_name,
                "source_dirs": [str(directory) for directory in dirs],
                "dat": str(dat.path) if dat else (str(dat_path) if dat_path else None),
                "dat_error": dat_error,
                "verified_discs": verified,
                "unverified_discs": unverified,
                # Sólo nombres: ningún byte de clave pasa por el artefacto ni por el log.
                "key_ids": key_ids,
                "key_material": "nunca: identificadores solamente",
                "iso9660": f"CD001 en 0x{ISO9660_PRIMARY_VD_OFFSET:x}",
                "decryption": "fuera del adaptador: la clave es un artefacto separado",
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
