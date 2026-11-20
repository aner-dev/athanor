#!/usr/bin/env python3
"""Publicador del corpus de juegos: verified/<platform>/ -> media/games/<platform>/.

Es el writer único de `media/games` (ADR-129 §2, docs/guides/arr-stack-topology.md
§Pata videojuegos). No resuelve fuentes, no descarga, no llama a Kubernetes y no
toca secretos: sólo lee un manifiesto JSONL con veredictos y copia bytes ya
verificados, de forma idempotente, dentro del mismo PVC `qbittorrent-data`.

La interfaz de integridad es la misma forma que el resto del R Stack:
`verify(candidate, verifier_ref) -> verdict`. Este proceso NO verifica con DAT:
consume el campo `verification` que el verificador ya escribió, y vuelve a medir
sha256/tamaño en staging antes de publicar. Cambiar el verificador (DAT, FLAC,
perfil de calidad) no cambia este código.

Entradas (variables de entorno, con defaults del pod):
  GAMES_PUBLISH_STAGING  raíz del host montada RO (`~/roms`); default /staging
  GAMES_PUBLISH_DATA     raíz del PVC `qbittorrent-data`; default /data

Códigos de salida: 0 ok · 2 uso inválido · 3 staging o manifiesto ausente · 8
manifiesto inconsistente / bytes de staging divergentes · 9 sin entrada VERIFIED
· 10 conflicto en destino.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
from pathlib import Path

EXIT_OK = 0
EXIT_USAGE = 2
EXIT_MISSING = 3
EXIT_MANIFEST = 8
EXIT_UNVERIFIED = 9
EXIT_CONFLICT = 10

PLATFORM_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
MANIFEST_RELPATH = Path("incoming") / "manifest.jsonl"
LEGACY_MANIFEST_RELPATH = Path("manifest.jsonl")
VERIFIED_DIR = "verified"
LIBRARY_RELPATH = Path("media") / "games"
CHUNK = 1024 * 1024


class PublishError(Exception):
    exit_code = 1


class Missing(PublishError):
    exit_code = EXIT_MISSING


class ManifestError(PublishError):
    exit_code = EXIT_MANIFEST


class NotVerified(PublishError):
    exit_code = EXIT_UNVERIFIED


class Conflict(PublishError):
    exit_code = EXIT_CONFLICT


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(CHUNK), b""):
            digest.update(chunk)
    return digest.hexdigest()


def safe_component(value: object, label: str) -> str:
    """Un nombre de plataforma/archivo nunca puede contener separadores."""
    if (
        not isinstance(value, str)
        or not value
        or value in (".", "..")
        or "/" in value
        or "\\" in value
        or "\x00" in value
    ):
        raise ManifestError(f"{label} inválido: {value!r}")
    return value


def manifest_location(staging: Path) -> Path:
    if not staging.is_dir():
        raise Missing(f"no existe la zona verificada del host: {staging}")
    for relative in (MANIFEST_RELPATH, LEGACY_MANIFEST_RELPATH):
        candidate = staging / relative
        if candidate.is_file():
            return candidate
    raise Missing(f"sin manifest.jsonl en {staging / MANIFEST_RELPATH}")


def read_verdicts(manifest: Path, platform_filter: str | None) -> dict:
    """Último veredicto por (platform, file); sólo se publica VERIFIED.

    La última entrada manda: un VERIFIED viejo no puede revivir a un artefacto
    cuyo veredicto fue corregido después. Firmware/kind no media se ignoran.
    """
    try:
        lines = manifest.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise ManifestError(f"no se pudo leer {manifest}: {exc}") from exc

    last: dict[tuple[str, str], dict] = {}
    for lineno, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            rec = json.loads(line)
        except json.JSONDecodeError as exc:
            raise ManifestError(f"JSON inválido en {manifest}:{lineno}: {exc}") from exc
        if not isinstance(rec, dict):
            raise ManifestError(f"entrada no objeto en {manifest}:{lineno}")
        platform = rec.get("platform")
        if not isinstance(platform, str) or not PLATFORM_RE.fullmatch(platform):
            raise ManifestError(f"plataforma inválida en {manifest}:{lineno}: {platform!r}")
        name = safe_component(rec.get("file"), f"file en {manifest}:{lineno}")
        last[(platform, name)] = {"line": lineno, "record": rec}

    if platform_filter:
        last = {key: value for key, value in last.items() if key[0] == platform_filter}

    verdicts: dict[tuple[str, str], dict] = {}
    for (platform, name), item in last.items():
        rec = item["record"]
        if rec.get("kind") in ("firmware", "bios"):
            continue
        if rec.get("verification") != "VERIFIED":
            continue
        digest = rec.get("sha256")
        if not isinstance(digest, str) or not SHA256_RE.fullmatch(digest.lower()):
            raise ManifestError(f"sha256 inválido en {manifest}:{item['line']}: {digest!r}")
        size = rec.get("size")
        if size is not None and (
            isinstance(size, bool) or not isinstance(size, int) or size < 0
        ):
            raise ManifestError(f"size inválido en {manifest}:{item['line']}: {size!r}")
        verdicts[(platform, name)] = {
            "sha256": digest.lower(),
            "size": size,
            "verifier_ref": rec.get("verifier_ref") or rec.get("dat_ref") or "unspecified",
            "line": item["line"],
        }

    if not verdicts:
        raise NotVerified(f"sin entrada VERIFIED en {manifest}")
    return verdicts


def staged_source(staging: Path, platform: str, name: str) -> Path:
    source = staging / VERIFIED_DIR / platform / name
    try:
        source.resolve().relative_to(staging.resolve())
    except ValueError as exc:
        raise ManifestError(f"la ruta verificada sale de {staging}: {source}") from exc
    if not source.is_file():
        raise ManifestError(f"falta bytes verificados: {source}")
    return source


def check_source(source: Path, expected: dict) -> None:
    actual = sha256_file(source)
    if actual != expected["sha256"]:
        raise ManifestError(
            f"hash de staging diverge: {source}: esperado {expected['sha256']}, actual {actual}"
        )
    if expected["size"] is not None and source.stat().st_size != expected["size"]:
        raise ManifestError(f"tamaño de staging diverge: {source}")


def check_destination(destination: Path, expected: dict) -> bool:
    """True si el destino ya contiene exactamente los bytes verificados."""
    if not destination.exists():
        return False
    if not destination.is_file():
        raise Conflict(f"el destino no es un archivo regular: {destination}")
    if sha256_file(destination) != expected["sha256"]:
        raise Conflict(f"el destino tiene otros bytes; no se sobrescribe: {destination}")
    if expected["size"] is not None and destination.stat().st_size != expected["size"]:
        raise Conflict(f"el destino tiene otro tamaño; no se sobrescribe: {destination}")
    return True


def publish_one(source: Path, destination: Path, expected: dict, dry_run: bool) -> str:
    check_source(source, expected)
    if check_destination(destination, expected):
        return "skip"
    if dry_run:
        return "would-publish"

    destination.parent.mkdir(parents=True, exist_ok=True)
    # Temporal en el MISMO directorio: os.replace es atómico dentro del PVC.
    temporary = destination.with_name(f".{destination.name}.games-publish.{os.getpid()}.tmp")
    if temporary.exists():
        temporary.unlink()  # huérfano de una pasada anterior; nunca el destino
    with source.open("rb") as incoming, temporary.open("xb") as outgoing:
        shutil.copyfileobj(incoming, outgoing, CHUNK)
        outgoing.flush()
        os.fsync(outgoing.fileno())
    os.replace(temporary, destination)
    if sha256_file(destination) != expected["sha256"]:
        destination.unlink()  # artefacto creado por esta pasada, nunca bytes previos
        raise ManifestError(f"hash distinto tras publicar: {destination}")
    return "publish"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--platform", help="slug de plataforma; por defecto todas las VERIFIED")
    parser.add_argument("--dry-run", action="store_true", help="comprueba y no escribe")
    args = parser.parse_args(argv)
    if args.platform and not PLATFORM_RE.fullmatch(args.platform):
        print(f"plataforma inválida: {args.platform!r}", file=sys.stderr)
        return EXIT_USAGE

    staging = Path(os.environ.get("GAMES_PUBLISH_STAGING", "/staging")).expanduser()
    data = Path(os.environ.get("GAMES_PUBLISH_DATA", "/data")).expanduser()
    library = data / LIBRARY_RELPATH

    try:
        manifest = manifest_location(staging)
        verdicts = read_verdicts(manifest, args.platform)
        for (platform, name), expected in sorted(verdicts.items()):
            source = staged_source(staging, platform, name)
            destination = library / platform / name
            action = publish_one(source, destination, expected, args.dry_run)
            print(
                f"{action} {platform}/{name} -> {destination} "
                f"sha256={expected['sha256']} verifier_ref={expected['verifier_ref']}"
            )
    except PublishError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return exc.exit_code
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
