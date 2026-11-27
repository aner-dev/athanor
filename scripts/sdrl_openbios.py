#!/usr/bin/env python3
"""sdrl_openbios.py — adaptador de firmware OpenBIOS (MIT).

Por qué este adaptador existe primero (S2): es una **fuente de firmware**, no
una fuente de bytes de juego. Es legal, es verificable sin ambigüedad y permite
ejercitar el motor completo sin tocar una sola ROM con copyright.

Identidad esperada del archivo canónico:

| Propiedad | Valor |
|---|---|
| tamaño    | 524288 bytes (512 KiB), exacto |
| firma     | `OpenBIOS` en el offset `0x78` |
| licencia  | MIT (PCSX-Redux contributors) |
| `source_type` | `author_license` |
| `grantor` | `PCSX-Redux contributors (MIT)` |

La comprobación de firma replica la de DuckStation (`src/core/bios.cpp`), que
identifica el BIOS por tamaño + bytes de firma en el header.

La distribución canónica es el tarball de Canoeboot (`SOURCE_URL`, member
`SOURCE_MEMBER`): el build de PCSX-Redux distribuido como release del proyecto
libre. La identidad la da el `.bin` (tamaño + firma), no el contenedor — el
`.sha256` de upstream no matchea su propio tarball (ver nota en `SOURCE_URL`).

Reglas de escritura:

- el archivo se verifica **antes** de tocar el destino y se escribe de forma
  atómica (temporal en el mismo directorio + `os.replace`): un fallo de
  verificación no deja destino parcial ni pisa el firmware anterior;
- la procedencia se escribe al lado, en `<destino>.provenance.json`;
- el destino por defecto es `~/.config/duckstation/bios/openbios.bin`. Este
  adaptador nunca escribe dentro de `~/roms`: el firmware vive en la config del
  emulador, no en el corpus (S5).

Override offline para tests: `SDRL_OPENBIOS_LOCAL=<archivo>` usa un archivo
local en lugar de la descarga. Los tests no tocan la red.

Uso:
    sdrl_openbios.py --local firmware.bin --destination /tmp/openbios.bin
    sdrl.py firmware --source openbios-mit

Códigos de salida del CLI de este archivo:
    0 ok · 2 uso inválido · 3 origen ausente · 9 verificación no VERIFIED
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import sys
import tarfile
import tempfile
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from sdrl import (  # noqa: E402
    KIND_FIRMWARE,
    VERIFIED,
    Artifact,
    Candidate,
    SourceDriver,
    SourceUnavailable,
    VerificationFailed,
)

SOURCE_ID = "openbios-mit"
SOURCE_REPO = "https://github.com/grumpycoders/pcsx-redux"
# Distribución canónica: Canoeboot empaqueta el build de PCSX-Redux. El .bin
# suelto NO existe en el repo (medido 2026-11-19: 404 en raw/main). Nota de
# provenance: el .sha256 que Canoeboot publica para este tarball no coincide
# con el tarball servido (dos descargas idénticas, hash propio 11f6988e…,
# declarado c4b8303f…) — por eso la identidad ACÁ es tamaño + firma del .bin,
# nunca el hash del contenedor.
SOURCE_URL = "https://rsync.canoeboot.org/26.11rev12/roms/canoeboot-26.11rev12-pcsx-redux-default.tar.xz"
SOURCE_MEMBER = "elf/pcsx-redux/default/default/noconfig/openbios.bin"
LICENSE = "MIT"
GRANTOR = "PCSX-Redux contributors (MIT)"
SOURCE_TYPE = "author_license"
PLATFORM = "psx"
TITLE = "OpenBIOS (MIT)"
EXPECTED_SIZE = 524288
SIGNATURE = b"OpenBIOS"
SIGNATURE_OFFSET = 0x78
ENV_LOCAL = "SDRL_OPENBIOS_LOCAL"
PROVENANCE_SUFFIX = ".provenance.json"
DUCKSTATION_BIOS_DIR = Path(".config") / "duckstation" / "bios"
FIRMWARE_NAME = "openbios.bin"


def default_destination() -> Path:
    """Ruta verificada en este host para `duckstation-qt-bin` (AUR)."""
    return Path.home() / DUCKSTATION_BIOS_DIR / FIRMWARE_NAME


def provenance_path(destination) -> Path:
    destination = Path(destination)
    return destination.with_name(destination.name + PROVENANCE_SUFFIX)


def local_source() -> Path | None:
    value = os.environ.get(ENV_LOCAL)
    return Path(value).expanduser() if value else None


def sha256_bytes(payload: bytes) -> str:
    return hashlib.sha256(payload).hexdigest()


def write_atomic(destination: Path, payload: bytes) -> None:
    """Temporal en el mismo directorio + replace: sin destino parcial a la vista."""
    destination.parent.mkdir(parents=True, exist_ok=True)
    handle, tmp_name = tempfile.mkstemp(
        prefix=destination.name + ".", suffix=".sdrl-tmp", dir=str(destination.parent)
    )
    try:
        with os.fdopen(handle, "wb") as file_handle:
            file_handle.write(payload)
            file_handle.flush()
            os.fsync(file_handle.fileno())
        os.replace(tmp_name, destination)
    except BaseException:
        Path(tmp_name).unlink(missing_ok=True)
        raise


class OpenBiosDriver(SourceDriver):
    """Fuente de firmware OpenBIOS MIT para PS1 (DuckStation)."""

    source_id = SOURCE_ID
    kind = KIND_FIRMWARE

    def resolve(self, query: str = "") -> list[Candidate]:
        local = local_source()
        return [
            Candidate(
                source_id=SOURCE_ID,
                title=TITLE,
                platform=PLATFORM,
                source_type=SOURCE_TYPE,
                grantor=GRANTOR,
                kind=KIND_FIRMWARE,
                authorization_ref=SOURCE_REPO,
                payload={
                    "url": SOURCE_URL,
                    "repo": SOURCE_REPO,
                    "license": LICENSE,
                    "expected_size": EXPECTED_SIZE,
                    "signature": SIGNATURE.decode("ascii"),
                    "signature_offset": SIGNATURE_OFFSET,
                    "local": str(local) if local else None,
                },
            )
        ]

    def fetch(self, candidate: Candidate, destination) -> Artifact:
        destination = Path(destination).expanduser()
        payload, origin = self._read(candidate)
        self._verify(payload, candidate)
        write_atomic(destination, payload)
        digest = sha256_bytes(payload)
        provenance = {
            "source_id": SOURCE_ID,
            "title": TITLE,
            "license": LICENSE,
            "source_type": SOURCE_TYPE,
            "grantor": GRANTOR,
            "source": origin,
            "sha256": digest,
            "size": len(payload),
            "signature": SIGNATURE.decode("ascii"),
            "signature_offset": SIGNATURE_OFFSET,
            "verification": VERIFIED,
            "destination": str(destination),
            "fetched_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        }
        write_atomic(
            provenance_path(destination),
            (json.dumps(provenance, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode("utf-8"),
        )
        return Artifact(
            source_id=SOURCE_ID,
            title=TITLE,
            platform=PLATFORM,
            path=destination,
            sha256=digest,
            size=len(payload),
            verification=VERIFIED,
            source_type=SOURCE_TYPE,
            grantor=GRANTOR,
            kind=KIND_FIRMWARE,
            origin=origin,
            extra={"provenance": str(provenance_path(destination))},
        )

    def _read(self, candidate: Candidate) -> tuple[bytes, str]:
        local = Path(candidate.payload["local"]) if candidate.payload.get("local") else local_source()
        if local is not None:
            local = Path(local).expanduser()
            if not local.is_file():
                raise SourceUnavailable(f"no existe el firmware local: {local} ({ENV_LOCAL})")
            return local.read_bytes(), str(local)
        url = candidate.payload.get("url", SOURCE_URL)
        member = candidate.payload.get("member", SOURCE_MEMBER)
        with urllib.request.urlopen(url, timeout=120) as response:
            container = response.read()
        if url.endswith(".tar.xz"):
            # Lectura in-memory del miembro: nunca se extraen paths del archivo
            # al filesystem, así que no hay superficie de path traversal.
            try:
                with tarfile.open(fileobj=io.BytesIO(container), mode="r:xz") as archive:
                    info = archive.getmember(member)
                    firmware = archive.extractfile(info)
                    if firmware is None:
                        raise SourceUnavailable(f"el miembro '{member}' no es un archivo regular en {url}")
                    return firmware.read(), f"{url}!{member}"
            except tarfile.TarError as exc:
                raise SourceUnavailable(f"no se pudo leer '{member}' desde {url}: {exc}") from exc
        return container, url

    def _verify(self, payload: bytes, candidate: Candidate) -> None:
        expected_size = candidate.payload.get("expected_size", EXPECTED_SIZE)
        if len(payload) != expected_size:
            raise VerificationFailed(
                f"tamaño {len(payload)} != esperado {expected_size} bytes: no es el OpenBIOS canónico"
            )
        offset = candidate.payload.get("signature_offset", SIGNATURE_OFFSET)
        signature = candidate.payload.get("signature", SIGNATURE.decode("ascii")).encode("ascii")
        found = payload[offset:offset + len(signature)]
        if found != signature:
            raise VerificationFailed(
                f"firma ausente: se esperaba {signature.decode('ascii')} en el offset {hex(offset)} "
                f"y se leyó {found!r}"
            )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Adaptador de firmware OpenBIOS (MIT).")
    parser.add_argument("--destination", default=None, help=f"destino (default {default_destination()})")
    parser.add_argument("--local", default=None, help=f"archivo local en lugar de la descarga ({ENV_LOCAL})")
    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    if args.local:
        os.environ[ENV_LOCAL] = args.local
    driver = OpenBiosDriver()
    destination = Path(args.destination).expanduser() if args.destination else default_destination()
    try:
        artifact = driver.fetch(driver.resolve()[0], destination)
    except (SourceUnavailable, VerificationFailed) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return exc.exit_code
    print(f"firmware {artifact.path}")
    print(f"  sha256 {artifact.sha256}")
    print(f"  procedencia {provenance_path(artifact.path)}")
    print(f"  verificación {artifact.verification}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
