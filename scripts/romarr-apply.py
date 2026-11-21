#!/usr/bin/env python3
"""romarr-apply.py — aplica un perfil declarativo a `/config/romarr.json`.

Molde de `scripts/emu-apply.py`, pero con JSON en vez de INI: el perfil
(`config/arr-stack/romarr/profile.json`) posee un objeto `managed` que se
aplana a paths `a.b`; `secrets` mapea paths a NOMBRES de variables de entorno,
nunca a valores. El applier:

- hace merge de los paths declarados y preserva las claves no gestionadas;
- resuelve los secretos del entorno en cada ejecución y nunca los imprime;
- crea un backup `<target>.bak-<UTC>` una sola vez, antes de la primera
  escritura gestionada;
- escribe de forma atómica (temporal en el mismo dir + `os.replace`) y
  verifica por readback **todos** los paths gestionados;
- `--check` es read-only: compara, informa drift y no escribe nada.

Nunca crea el config dir ni el archivo destino: los crea ROMarr en su primer
arranque. No habilita fuentes, plugins ni trackers: eso es decisión del
operador (plan ROMarr, S4/S5).

Uso:
    python3 scripts/romarr-apply.py
    python3 scripts/romarr-apply.py --check
    python3 scripts/romarr-apply.py --config-dir /tmp/config --profile perfil.json

Códigos de salida:
    0 ok (aplicado, o sin drift en `--check`)
    2 uso inválido, perfil/estado inválido o variable de entorno ausente
    3 drift (`--check`) o readback que no coincide
    4 falta el config dir o el archivo destino (no se crean)
"""
from __future__ import annotations

import argparse
import copy
import json
import os
import re
import stat
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROFILE = REPO_ROOT / "config" / "arr-stack" / "romarr" / "profile.json"
DEFAULT_CONFIG_DIR = Path("/config")

EXIT_OK = 0
EXIT_USAGE = 2
EXIT_DRIFT = 3
EXIT_MISSING = 4

ENV_NAME_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
REDACTED = "<redacted>"


class ProfileError(Exception):
    """Perfil inválido, estado destino inválido o entorno incompleto (→ exit 2)."""


class TargetError(Exception):
    """Falta el config dir o el archivo destino (→ exit 4)."""


def valid_path(path: object, label: str) -> str:
    """Un path de hoja es `a.b`: segmentos no vacíos y sin puntos literalmente."""
    if not isinstance(path, str) or not path:
        raise ProfileError(f"{label}: path inválido: {path!r}")
    for part in path.split("."):
        if not part:
            raise ProfileError(f"{label}: path inválido: {path!r}")
    return path


def flatten_managed(node: dict, prefix: str = "", out: dict | None = None) -> dict:
    """Aplana `managed` a {path: valor escalar}, preservando el orden declarado."""
    if out is None:
        out = {}
    for key, value in node.items():
        leaf = valid_path(key, "managed")
        path = f"{prefix}.{leaf}" if prefix else leaf
        if isinstance(value, dict):
            if not value:
                raise ProfileError(f"managed.{path}: objeto vacío sin hojas")
            flatten_managed(value, path, out)
        elif isinstance(value, (str, int, float, bool)) or value is None:
            if path in out:
                raise ProfileError(f"path gestionado duplicado: {path}")
            out[path] = value
        else:
            raise ProfileError(
                f"managed.{path}: valor no escalar ({type(value).__name__})"
            )
    return out


def check_collisions(values: dict) -> None:
    """Rechaza un path que sea prefijo de otro (un objeto no puede ser hoja)."""
    paths = sorted(values)
    for index, path in enumerate(paths):
        for other in paths[index + 1:]:
            if other.startswith(path + "."):
                raise ProfileError(f"paths gestionados solapados: {path} y {other}")


def load_profile(path: Path) -> tuple[str, dict, set[str]]:
    """Devuelve (nombre del target, {path: valor}, paths secretos)."""
    try:
        profile = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise ProfileError(f"perfil inexistente: {path}") from exc
    except (OSError, json.JSONDecodeError) as exc:
        raise ProfileError(f"perfil inválido ({path}): {exc}") from exc
    if not isinstance(profile, dict):
        raise ProfileError(f"perfil inválido ({path}): esperaba un objeto JSON")

    version = profile.get("version")
    if type(version) is not int or version != 1:
        raise ProfileError(f"version de perfil no soportada: {version!r} (esperaba 1)")

    target = profile.get("target")
    if (not isinstance(target, str) or not target or target in (".", "..")
            or "/" in target or "\\" in target):
        raise ProfileError(f"target inválido (debe ser un nombre de archivo): {target!r}")

    managed = profile.get("managed")
    if not isinstance(managed, dict) or not managed:
        raise ProfileError("managed debe ser un objeto no vacío")
    values = flatten_managed(managed)

    secrets = profile.get("secrets")
    if not isinstance(secrets, dict):
        raise ProfileError("secrets debe ser un objeto (path -> NOMBRE de env var)")
    secret_paths: set[str] = set()
    for raw_path, env_name in secrets.items():
        path_name = valid_path(raw_path, "secrets")
        if path_name in values:
            raise ProfileError(f"path declarado en managed y secrets: {path_name}")
        if not isinstance(env_name, str) or not ENV_NAME_RE.fullmatch(env_name):
            raise ProfileError(f"secrets.{path_name}: nombre de env var inválido: {env_name!r}")
        resolved = os.environ.get(env_name)
        if not resolved:
            raise ProfileError(
                f"variable de entorno ausente o vacía para secrets.{path_name}: {env_name}"
            )
        values[path_name] = resolved
        secret_paths.add(path_name)
    check_collisions(values)
    return target, values, secret_paths


def read_value(data: dict, path: str) -> tuple[object, bool]:
    """Lee un path anidado; el boolean distingue 'ausente' de 'null'."""
    node = data
    for part in path.split("."):
        if not isinstance(node, dict) or part not in node:
            return None, False
        node = node[part]
    return node, True


def same_value(seen: object, exists: bool, expected: object) -> bool:
    # `type` evita que True y 1 (o 1 y 1.0) se confundan en el readback.
    return exists and type(seen) is type(expected) and seen == expected


def find_changes(data: dict, values: dict) -> list[tuple[str, object, object]]:
    changes = []
    for path, expected in values.items():
        seen, exists = read_value(data, path)
        if not same_value(seen, exists, expected):
            changes.append((path, seen if exists else None, expected))
    return changes


def set_value(data: dict, path: str, value: object) -> None:
    """Escribe un path anidado sin reemplazar objetos ajenos existentes."""
    parts = path.split(".")
    node = data
    for part in parts[:-1]:
        child = node.get(part)
        if child is None:
            node[part] = child = {}
        elif not isinstance(child, dict):
            raise ProfileError(f"target: no se puede escribir {path}: {part} no es objeto")
        node = child
    node[parts[-1]] = value


def load_target(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except OSError as exc:
        raise TargetError(f"no se puede leer el target ({path}): {exc}") from exc
    except json.JSONDecodeError as exc:
        raise ProfileError(f"target inválido ({path}): {exc}") from exc
    if not isinstance(data, dict):
        raise ProfileError(f"target inválido ({path}): esperaba un objeto JSON")
    return data


def show(value: object) -> str:
    return "<missing>" if value is None else json.dumps(value, ensure_ascii=True)


def report_change(kind: str, path: str, old: object, new: object, secrets: set[str]) -> None:
    left = REDACTED if path in secrets else show(old)
    right = REDACTED if path in secrets else show(new)
    print(f"{kind} {path}: {left} != {right}")


def backup_once(target: Path) -> Path | None:
    """Copia `<target>.bak-<UTC>` una sola vez; no pisa un backup existente."""
    if any(target.parent.glob(target.name + ".bak-*")):
        return None
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    destination = target.with_name(f"{target.name}.bak-{stamp}")
    destination.write_bytes(target.read_bytes())
    os.chmod(destination, stat.S_IMODE(target.stat().st_mode))
    return destination


def write_atomic(target: Path, payload: bytes) -> None:
    descriptor, tmp_path = tempfile.mkstemp(
        dir=str(target.parent), prefix=f".{target.name}.", suffix=".tmp"
    )
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(payload)
        os.chmod(tmp_path, stat.S_IMODE(target.stat().st_mode))
        os.replace(tmp_path, target)
    except BaseException:
        try:
            os.unlink(tmp_path)
        except FileNotFoundError:
            pass
        raise


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="romarr-apply.py",
        description=(
            "Aplica un perfil declarativo a romarr.json: mergea los paths de "
            "`managed`, resuelve `secrets` del entorno y preserva claves ajenas."
        ),
    )
    parser.add_argument(
        "--config-dir", metavar="DIR", default=str(DEFAULT_CONFIG_DIR),
        help=f"config dir de ROMarr (default: {DEFAULT_CONFIG_DIR})",
    )
    parser.add_argument(
        "--profile", metavar="FILE", default=str(DEFAULT_PROFILE),
        help=f"perfil JSON declarativo (default: {DEFAULT_PROFILE})",
    )
    parser.add_argument(
        "--check", action="store_true",
        help="no escribe: exit 3 si hay drift, 0 si coincide",
    )
    return parser.parse_args(argv)


def run(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    config_dir = Path(args.config_dir).expanduser()
    target: Path | None = None
    try:
        target_name, values, secrets = load_profile(Path(args.profile).expanduser())
        target = config_dir / target_name
        if not config_dir.is_dir():
            raise TargetError(f"config dir inexistente: {config_dir} (refusing to create)")
        if not target.is_file():
            raise TargetError(f"{target_name} inexistente: {target} (refusing to create)")
        data = load_target(target)
    except TargetError as exc:
        print(f"romarr-apply: error: {exc}", file=sys.stderr)
        return EXIT_MISSING
    except ProfileError as exc:
        print(f"romarr-apply: error: {exc}", file=sys.stderr)
        return EXIT_USAGE

    changes = find_changes(data, values)
    total = len(values)

    if args.check:
        if not changes:
            print(f"romarr-apply: no drift ({total} managed paths match {target})")
            return EXIT_OK
        for path, old, new in changes:
            report_change("drift", path, old, new, secrets)
        print(
            f"romarr-apply: drift in {len(changes)} of {total} managed paths ({target})"
        )
        return EXIT_DRIFT

    if not changes:
        print(f"romarr-apply: no drift ({total} managed paths unchanged in {target})")
        return EXIT_OK

    try:
        merged = copy.deepcopy(data)
        for path, _old, new in changes:
            set_value(merged, path, new)
        payload = (json.dumps(merged, indent=2) + "\n").encode("utf-8")
    except ProfileError as exc:
        print(f"romarr-apply: error: {exc}", file=sys.stderr)
        return EXIT_USAGE

    try:
        backup = backup_once(target)
        write_atomic(target, payload)
    except OSError as exc:
        print(f"romarr-apply: error: no se pudo escribir {target}: {exc}", file=sys.stderr)
        return EXIT_DRIFT

    # Verificación por efecto: releer del disco y comparar contra el perfil.
    try:
        observed = load_target(target)
    except (ProfileError, TargetError) as exc:
        print(f"romarr-apply: error: readback falló ({target}): {exc}", file=sys.stderr)
        return EXIT_DRIFT
    mismatches = []
    for path, expected in values.items():
        seen, exists = read_value(observed, path)
        if not same_value(seen, exists, expected):
            mismatches.append((path, seen if exists else None, expected))
    for path, seen, expected in mismatches:
        report_change("readback mismatch", path, seen, expected, secrets)
    if mismatches:
        print(
            f"romarr-apply: error: readback no coincide en {len(mismatches)} de "
            f"{total} paths ({target})",
            file=sys.stderr,
        )
        return EXIT_DRIFT

    for path, old, new in changes:
        report_change("updated", path, old, new, secrets)
    detail = f"; backup {backup.name}" if backup else "; backup ya existía"
    print(
        f"romarr-apply: wrote {target} "
        f"({len(changes)} updated, {total - len(changes)} unchanged{detail})"
    )
    return EXIT_OK


def main() -> int:
    return run(sys.argv[1:])


if __name__ == "__main__":
    sys.exit(main())
