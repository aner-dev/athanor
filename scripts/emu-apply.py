#!/usr/bin/env python3
"""emu-apply.py — aplica un perfil de emulador declarativo a su settings.ini.

Convención: `docs/conventions/runtime-settings-as-code.md`. El perfil
(uno de `config/arr-stack/emu/duckstation.toml`, `pcsx2.toml` o `dolphin.toml`)
declara, en `[meta] managed_keys`, la lista **exacta** de claves que posee.
Este applier hace un merge quirúrgico:

- escribe sólo las claves declaradas en `managed_keys`;
- preserva el resto del archivo byte por byte (no hay round-trip por
  configparser: se editan líneas, así que comentarios, orden, espaciado y
  secciones ajenas quedan intactos);
- agrega una sección o clave sólo si la declarada falta;
- crea un backup one-time `<settings.ini>.bak-<UTC>` antes de la primera
  escritura gestionada y no lo repite en applies posteriores;
- escribe de forma atómica (temporal en el mismo directorio + `os.replace`) y
  verifica por readback después de escribir.

Nunca crea el config dir ni el settings.ini (los crea el emulador en su primera
ejecución) y nunca escribe archivos de BIOS/firmware: eso es del registry SDRL
(`sdrl.py firmware --source openbios-mit`).

Un perfil puede declarar `[meta] home_config_dir` (ruta relativa al `--home`,
sin `..`) para elegir su config dir por defecto: los perfiles de PCSX2 y Dolphin
lo usan porque sus targets documentados no viven en `.config/duckstation`.
`--config-dir` explícito sigue ganando. La tabla `[input]` de un perfil es data
de andamiaje y el applier la ignora: el token `unmeasured` como palabra está
prohibido en cualquier valor de `managed_keys` (con cualquier capitalización,
espacios o contexto) para que un placeholder de controlador nunca llegue a un ini.

Uso:
    python3 scripts/emu-apply.py                     # aplicar al config real
    python3 scripts/emu-apply.py --check             # sólo verificar drift
    python3 scripts/emu-apply.py --home /tmp/h --config-dir /tmp/h/conf
    python3 scripts/emu-apply.py --profile config/arr-stack/emu/pcsx2.toml --home /tmp/h

Códigos de salida:
    0 ok (aplicado, o sin drift en `--check`)
    2 uso inválido o perfil inválido
    3 drift detectado (`--check`) o readback que no coincide
    4 falta el config dir o el settings.ini (no se crean)
"""
from __future__ import annotations

import argparse
import os
import re
import stat
import sys
import tempfile
import tomllib
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROFILE = REPO_ROOT / "config" / "arr-stack" / "emu" / "duckstation.toml"

EXIT_OK = 0
EXIT_USAGE = 2
EXIT_DRIFT = 3
EXIT_MISSING = 4

HEADER_RE = re.compile(r"^\s*\[(?P<name>[^\]]+)\]\s*$")

DEFAULT_HOME_CONFIG_DIR = ".config/duckstation"
UNMEASURED_TOKEN_RE = re.compile(r"\bunmeasured\b", re.IGNORECASE)


class ProfileError(Exception):
    """El perfil declarativo es inválido (→ exit 2)."""


class TargetError(Exception):
    """Falta el config dir o el settings.ini (→ exit 4)."""


def render_value(value: object, home: Path, label: str) -> str:
    """Serializa un valor TOML al formato del settings.ini de DuckStation."""
    if isinstance(value, bool):
        rendered = "true" if value else "false"
    elif isinstance(value, int):
        rendered = str(value)
    elif isinstance(value, float):
        rendered = repr(value)
    elif isinstance(value, str):
        rendered = value
        if rendered == "~" or rendered.startswith("~/"):
            rendered = str(home) + rendered[1:]
    else:
        raise ProfileError(f"{label}: valor no escalar ({type(value).__name__})")
    if "\n" in rendered or "\r" in rendered:
        raise ProfileError(f"{label}: el valor no puede contener saltos de línea")
    return rendered


def validate_home_config_dir(value: object) -> str:
    """Ruta relativa al home, sin `..`, sin rutas absolutas ni '\\'."""
    if (
        not isinstance(value, str)
        or not value.strip()
        or "\\" in value
        or "\x00" in value
        or value.startswith(("/", "~"))
        or ".." in PurePosixPath(value).parts
    ):
        raise ProfileError(f"[meta] home_config_dir inválido: {value!r}")
    return str(PurePosixPath(value))


def load_profile(
    path: Path, home: Path
) -> tuple[str, str, str, str, list[tuple[str, str, str]]]:
    """Devuelve (nombre, config dir relativo, target, pista, managed entries)."""
    try:
        with path.open("rb") as handle:
            profile = tomllib.load(handle)
    except FileNotFoundError as exc:
        raise ProfileError(f"perfil inexistente: {path}") from exc
    except tomllib.TOMLDecodeError as exc:
        raise ProfileError(f"perfil inválido ({path}): {exc}") from exc

    meta = profile.get("meta")
    if not isinstance(meta, dict):
        raise ProfileError(f"perfil sin tabla [meta]: {path}")
    managed = meta.get("managed_keys")
    if not isinstance(managed, list) or not managed:
        raise ProfileError("[meta] managed_keys debe ser una lista no vacía")
    target = meta.get("target", "settings.ini")
    if not isinstance(target, str) or not target or "/" in target or "\\" in target:
        raise ProfileError(f"[meta] target inválido: {target!r}")
    home_config_dir = validate_home_config_dir(
        meta.get("home_config_dir", DEFAULT_HOME_CONFIG_DIR)
    )
    name = meta.get("name") if isinstance(meta.get("name"), str) else "emulador"
    display_name = "DuckStation" if name == "duckstation" else name
    hint = meta.get("run_hint")
    run_hint = hint if isinstance(hint, str) and hint else f"ejecutá {display_name} una vez"

    entries: list[tuple[str, str, str]] = []
    seen: set[tuple[str, str]] = set()
    for entry in managed:
        if not isinstance(entry, str) or "/" not in entry:
            raise ProfileError(f"entrada inválida en managed_keys: {entry!r}")
        section, key = entry.split("/", 1)
        section, key = section.strip(), key.strip()
        if not section or not key:
            raise ProfileError(f"entrada inválida en managed_keys: {entry!r}")
        identity = (section.lower(), key.lower())
        if identity in seen:
            raise ProfileError(f"clave duplicada en managed_keys: {entry}")
        seen.add(identity)
        table = profile.get(section)
        if not isinstance(table, dict) or key not in table:
            raise ProfileError(
                f"managed_keys declara {entry}, pero [{section}] no define {key}"
            )
        rendered = render_value(table[key], home, f"{section}/{key}")
        if UNMEASURED_TOKEN_RE.search(rendered):
            raise ProfileError(
                f"{section}/{key}: el token 'unmeasured' (cualquier capitalización "
                "o contexto) es un placeholder de [input], no puede entrar en managed_keys"
            )
        entries.append((section, key, rendered))
    return name, home_config_dir, target, run_hint, entries


def split_lines(text: str) -> list[str]:
    return text.splitlines(keepends=True)


def newline_of(lines: list[str]) -> str:
    for line in lines:
        if line.endswith("\r\n"):
            return "\r\n"
    return "\n"


def line_ending(line: str) -> str:
    if line.endswith("\r\n"):
        return "\r\n"
    if line.endswith("\n"):
        return "\n"
    return ""


def parse_key_line(line: str) -> tuple[str, str] | None:
    stripped = line.strip()
    if not stripped or stripped.startswith(("#", ";")):
        return None
    if HEADER_RE.match(line):
        return None
    if "=" not in stripped:
        return None
    key, value = stripped.split("=", 1)
    return key.strip(), value.strip()


def extract_values(text: str) -> dict[tuple[str, str], str]:
    """Mapa (sección, clave) en minúsculas → valor, leído del archivo."""
    values: dict[tuple[str, str], str] = {}
    section: str | None = None
    for line in split_lines(text):
        header = HEADER_RE.match(line)
        if header:
            section = header.group("name").strip()
            continue
        if section is None:
            continue
        parsed = parse_key_line(line)
        if parsed is None:
            continue
        values[(section.lower(), parsed[0].lower())] = parsed[1]
    return values


def merge(
    text: str, entries: list[tuple[str, str, str]]
) -> tuple[str, list[tuple[str, str | None, str]]]:
    """Merge quirúrgico. Devuelve (texto nuevo, [(clave, viejo, nuevo)])."""
    lines = split_lines(text)
    ending = newline_of(lines)

    # Índices por sección: dónde vive cada clave y dónde termina su contenido.
    sections: dict[str, dict] = {}
    current: dict | None = None
    for index, line in enumerate(lines):
        header = HEADER_RE.match(line)
        if header:
            current = sections.setdefault(
                header.group("name").strip().lower(),
                {"keys": {}, "end": index, "header": index},
            )
            continue
        if current is None:
            continue
        parsed = parse_key_line(line)
        if parsed is not None:
            current["keys"][parsed[0].lower()] = index
        if line.strip():
            current["end"] = index + 1

    replacements: dict[int, str] = {}
    insertions: dict[int, list[str]] = {}
    pending_sections: dict[str, list[str]] = {}
    changes: list[tuple[str, str | None, str]] = []

    for section, key, value in entries:
        label = f"{section}/{key}"
        state = sections.get(section.lower())
        if state is None:
            pending_sections.setdefault(section.lower(), []).append(f"{key} = {value}")
            changes.append((label, None, value))
            continue
        index = state["keys"].get(key.lower())
        if index is None:
            insertions.setdefault(state["end"], []).append(f"{key} = {value}{ending}")
            changes.append((label, None, value))
            continue
        old = parse_key_line(lines[index])
        old_value = old[1] if old else ""
        if old_value == value:
            continue
        endings = line_ending(lines[index]) or ending
        replacements[index] = f"{key} = {value}{endings}"
        changes.append((label, old_value, value))

    if not changes:
        return text, []

    out: list[str] = []
    for index, line in enumerate(lines):
        for extra in insertions.get(index, ()):
            out.append(extra)
        out.append(replacements.get(index, line))
    for extra in insertions.get(len(lines), ()):
        out.append(extra)

    for section, body in pending_sections.items():
        if out and not out[-1].endswith(("\n", "\r")):
            out[-1] = out[-1] + ending
        if out and out[-1].strip():
            out.append(ending)
        # Recupera la capitalización declarada por el perfil para el header.
        header_name = next(
            entry_section for entry_section, _, _ in entries
            if entry_section.lower() == section
        )
        out.append(f"[{header_name}]{ending}")
        for row in body:
            out.append(f"{row}{ending}")

    return "".join(out), changes


def backup_once(settings: Path) -> Path | None:
    """Copia `<settings>.bak-<UTC>` una sola vez; no pisa un backup existente."""
    if any(settings.parent.glob(settings.name + ".bak-*")):
        return None
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    destination = settings.with_name(f"{settings.name}.bak-{stamp}")
    destination.write_bytes(settings.read_bytes())
    os.chmod(destination, stat.S_IMODE(settings.stat().st_mode))
    return destination


def write_atomic(settings: Path, payload: bytes) -> None:
    descriptor, tmp_path = tempfile.mkstemp(
        dir=str(settings.parent), prefix=f".{settings.name}.", suffix=".tmp"
    )
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(payload)
        os.chmod(tmp_path, stat.S_IMODE(settings.stat().st_mode))
        os.replace(tmp_path, settings)
    except BaseException:
        try:
            os.unlink(tmp_path)
        except FileNotFoundError:
            pass
        raise


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="emu-apply.py",
        description=(
            "Aplica un perfil declarativo de emulador al settings.ini, tocando "
            "sólo las claves de [meta] managed_keys."
        ),
    )
    parser.add_argument("--home", metavar="DIR", default=None,
                        help="home para expandir `~` y default del config dir")
    parser.add_argument("--config-dir", metavar="DIR", default=None,
                        help="config dir del emulador (default: <home>/[meta] home_config_dir del perfil)")
    parser.add_argument("--profile", metavar="FILE", default=str(DEFAULT_PROFILE),
                        help=f"perfil TOML declarativo (default: {DEFAULT_PROFILE.name})")
    parser.add_argument("--check", action="store_true",
                        help="no escribe: exit 3 si hay drift, 0 si coincide")
    return parser.parse_args(argv)


def run(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    home = Path(args.home).expanduser() if args.home else Path(os.path.expanduser("~"))
    try:
        _, home_config_dir, target, run_hint, entries = load_profile(
            Path(args.profile), home
        )
        config_dir = (
            Path(args.config_dir).expanduser()
            if args.config_dir
            else home / home_config_dir
        )
        settings = config_dir / target
        if not config_dir.is_dir():
            raise TargetError(
                f"config dir inexistente: {config_dir} "
                f"({run_hint}; refusing to create it)"
            )
        if not settings.is_file():
            raise TargetError(
                f"{target} inexistente: {settings} "
                f"({run_hint}; refusing to create it)"
            )
    except TargetError as exc:
        print(f"emu-apply: error: {exc}", file=sys.stderr)
        return EXIT_MISSING
    except ProfileError as exc:
        print(f"emu-apply: error: {exc}", file=sys.stderr)
        return EXIT_USAGE

    source = settings.read_bytes().decode("utf-8", errors="surrogateescape")
    merged, changes = merge(source, entries)
    managed_total = len(entries)

    if args.check:
        if not changes:
            print(f"emu-apply: no drift ({managed_total} managed keys match {settings})")
            return EXIT_OK
        for label, old, new in changes:
            print(f"drift {label}: {old if old is not None else '<missing>'} != {new}")
        print(
            f"emu-apply: drift in {len(changes)} of {managed_total} managed keys "
            f"({settings})"
        )
        return EXIT_DRIFT

    if not changes:
        print(
            f"emu-apply: no drift ({managed_total} managed keys unchanged in {settings})"
        )
        return EXIT_OK

    backup = backup_once(settings)
    write_atomic(settings, merged.encode("utf-8", errors="surrogateescape"))

    # Verificación por efecto: releer del disco y comparar contra el perfil.
    observed = extract_values(settings.read_bytes().decode(
        "utf-8", errors="surrogateescape"))
    mismatches = [
        (f"{section}/{key}", observed.get((section.lower(), key.lower())), value)
        for section, key, value in entries
        if observed.get((section.lower(), key.lower())) != value
    ]
    for label, seen, expected in mismatches:
        print(
            f"readback mismatch {label}: "
            f"{seen if seen is not None else '<missing>'} != {expected}",
            file=sys.stderr,
        )
    if mismatches:
        print(
            f"emu-apply: error: readback no coincide en {len(mismatches)} claves "
            f"({settings})",
            file=sys.stderr,
        )
        return EXIT_DRIFT

    for label, old, new in changes:
        print(f"updated {label}: {old if old is not None else '<missing>'} -> {new}")
    detail = f"; backup {backup.name}" if backup else "; backup ya existía"
    print(
        f"emu-apply: wrote {settings} "
        f"({len(changes)} updated, {managed_total - len(changes)} unchanged{detail})"
    )
    return EXIT_OK


def main() -> int:
    return run(sys.argv[1:])


if __name__ == "__main__":
    sys.exit(main())
