#!/usr/bin/env python3
"""sdrl_dats.py — DAT XML (estilo Redump) como fuente de verdad de bytes.

Un DAT es la lista de lo que un volcado **debe** ser: por cada `<rom>` declara
nombre, tamaño exacto y CRC32, y opcionalmente MD5/SHA1. Este helper no
descarga, no corrige y no adivina: compara y dice qué no coincide.

Forma que entiende (una sola, la de Redump/No-Intro):

    <datafile>
      <game name="Final Fantasy VII (USA) (Disc 1)">
        <rom name="Final Fantasy VII (USA) (Disc 1).bin"
             size="644544912" crc="1a2b3c4d" md5="..." sha1="..."/>
      </game>
    </datafile>

Uso desde un adaptador:

    dat = load_dat("psx.dat")            # DatUnavailable / DatFormatError
    result = verify_file(archivo, dat)   # VerifyResult, con o sin match

Reglas:

- el tamaño se compara exacto y el CRC32 siempre: son la identidad mínima que
  el DAT declara para cada entrada;
- MD5/SHA1 se comparan **solo** cuando el DAT los declara: nunca se exige un
  algoritmo que el DAT no trae;
- sin entrada en el DAT no hay verificación posible: `ok=False`, `rom=None`;
- solo stdlib (hashlib/zlib/ElementTree) y lectura local: ningún byte sale ni
  entra por la red.
"""
from __future__ import annotations

import hashlib
import zlib
from dataclasses import dataclass
from pathlib import Path
from xml.etree import ElementTree

HEX_CRC = 8
HEX_MD5 = 32
HEX_SHA1 = 40
HEX_DIGITS = frozenset("0123456789abcdef")


class DatError(Exception):
    """Base de los errores de DAT."""


class DatUnavailable(DatError):
    """El DAT no está en disco o no se puede leer."""


class DatFormatError(DatError):
    """El DAT no tiene la forma <datafile>/<game>/<rom> que este helper entiende."""


@dataclass(frozen=True)
class DatRom:
    """Una entrada <rom>: qué bytes exactos declara el DAT."""

    name: str
    size: int
    crc: str
    md5: str | None = None
    sha1: str | None = None
    game: str | None = None

    @property
    def checked(self) -> tuple[str, ...]:
        """Algoritmos que este DAT declara (y que por lo tanto se comparan)."""
        algorithms = ["size", "crc32"]
        if self.md5:
            algorithms.append("md5")
        if self.sha1:
            algorithms.append("sha1")
        return tuple(algorithms)


@dataclass(frozen=True)
class Dat:
    """DAT cargado: todas sus entradas, en el orden del archivo."""

    path: Path
    roms: tuple[DatRom, ...]

    def find(self, name: str) -> DatRom | None:
        """Entrada para el nombre de archivo exacto, o None."""
        for rom in self.roms:
            if rom.name == name:
                return rom
        return None


@dataclass(frozen=True)
class VerifyResult:
    """Veredicto de un archivo contra el DAT (con o sin entrada)."""

    name: str
    ok: bool
    rom: DatRom | None
    size: int
    crc: str
    md5: str
    sha1: str
    checked: tuple[str, ...] = ()
    mismatch: str | None = None

    def __bool__(self) -> bool:
        return self.ok


def file_digests(path) -> tuple[int, str, str, str]:
    """(tamaño, crc32, md5, sha1) de un archivo en una sola pasada."""
    size = 0
    crc = 0
    md5 = hashlib.md5()
    sha1 = hashlib.sha1()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            size += len(chunk)
            crc = zlib.crc32(chunk, crc)
            md5.update(chunk)
            sha1.update(chunk)
    return size, f"{crc & 0xFFFFFFFF:08x}", md5.hexdigest(), sha1.hexdigest()


def load_dat(path) -> Dat:
    """Carga un DAT XML. Fail-closed: ausente o malformado levanta DatError."""
    dat_path = Path(path).expanduser()
    if not dat_path.is_file():
        raise DatUnavailable(f"no existe el DAT: {dat_path}")
    try:
        root = ElementTree.parse(dat_path).getroot()
    except ElementTree.ParseError as exc:
        raise DatFormatError(f"el DAT no es XML válido ({dat_path}): {exc}") from exc
    except OSError as exc:
        raise DatUnavailable(f"no se puede leer el DAT {dat_path}: {exc}") from exc
    if root.tag.lower() != "datafile":
        raise DatFormatError(f"el DAT {dat_path} no empieza en <datafile> (raíz: <{root.tag}>)")
    roms: list[DatRom] = []
    for game in root.iter("game"):
        game_name = (game.get("name") or "").strip() or None
        for rom in game.iter("rom"):
            roms.append(_rom_from_element(rom, game_name, dat_path))
    if not roms:
        raise DatFormatError(f"el DAT {dat_path} no declara ninguna entrada <rom>")
    return Dat(path=dat_path, roms=tuple(roms))


def verify_file(path, dat: Dat) -> VerifyResult:
    """Verifica tamaño + CRC32 (y MD5/SHA1 si el DAT los trae) de un archivo."""
    file_path = Path(path)
    size, crc, md5, sha1 = file_digests(file_path)
    rom = dat.find(file_path.name)
    if rom is None:
        return VerifyResult(
            name=file_path.name,
            ok=False,
            rom=None,
            size=size,
            crc=crc,
            md5=md5,
            sha1=sha1,
            mismatch=f"'{file_path.name}' no figura en el DAT {dat.path}",
        )
    problems: list[str] = []
    if size != rom.size:
        problems.append(f"tamaño {size} != {rom.size} esperado por el DAT")
    if crc != rom.crc:
        problems.append(f"crc32 {crc} != {rom.crc} esperado por el DAT")
    if rom.md5 and md5 != rom.md5:
        problems.append(f"md5 {md5} != {rom.md5} esperado por el DAT")
    if rom.sha1 and sha1 != rom.sha1:
        problems.append(f"sha1 {sha1} != {rom.sha1} esperado por el DAT")
    return VerifyResult(
        name=file_path.name,
        ok=not problems,
        rom=rom,
        size=size,
        crc=crc,
        md5=md5,
        sha1=sha1,
        checked=rom.checked,
        mismatch="; ".join(problems) or None,
    )


def _rom_from_element(element, game: str | None, dat_path: Path) -> DatRom:
    name = (element.get("name") or "").strip()
    if not name:
        raise DatFormatError(f"<rom> sin atributo name en {dat_path} (juego: {game or '?'})")
    size_raw = (element.get("size") or "").strip()
    try:
        size = int(size_raw)
    except ValueError:
        raise DatFormatError(
            f'<rom name="{name}"> sin size entero válido en {dat_path}: {size_raw!r}'
        ) from None
    if size < 0:
        raise DatFormatError(f'<rom name="{name}"> size negativo en {dat_path}: {size}')
    return DatRom(
        name=name,
        size=size,
        crc=_hex(element.get("crc"), HEX_CRC, "crc", name, dat_path),
        md5=_optional_hex(element.get("md5"), HEX_MD5, "md5", name, dat_path),
        sha1=_optional_hex(element.get("sha1"), HEX_SHA1, "sha1", name, dat_path),
        game=game,
    )


def _hex(value: str | None, length: int, label: str, name: str, dat_path: Path) -> str:
    raw = (value or "").strip().lower()
    if len(raw) != length or not set(raw) <= HEX_DIGITS:
        raise DatFormatError(
            f'<rom name="{name}"> {label} inválido en {dat_path}: {value!r} '
            f"(se esperaban {length} dígitos hex)"
        )
    return raw


def _optional_hex(value: str | None, length: int, label: str, name: str, dat_path: Path) -> str | None:
    if value is None or not value.strip():
        return None
    return _hex(value, length, label, name, dat_path)
