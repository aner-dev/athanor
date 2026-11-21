#!/usr/bin/env python3
"""Aplica el manifest de lanzamiento PC (T4) como datos, sin UI ni red.

El manifest declara títulos de Clase A (builds de PC de PS3/PS4 sobre
Proton/umu). Este script valida esa declaración, imprime el plan
(``--dry-run``), materializa un descriptor por título en un directorio de
estado, lo vuelve a leer (``readback``) y detecta desvíos (``--check``).
No lanza juegos, no llama a storefronts, no descarga y no lee secretos.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import sys
import tempfile
from typing import Any

EXIT_OK = 0
EXIT_INPUT = 1
EXIT_DRIFT = 3

SCHEMA_VERSION = 1
LAUNCHERS = {"Steam", "Heroic", "umu"}
ENV_KEYS = {"PROTON_ENABLE_WAYLAND", "SDL_GAMECONTROLLERCONFIG"}
TITLE_FIELDS = {
    "id",
    "title",
    "igdb_id",
    "steam_appid",
    "launcher",
    "executable",
    "compatdata",
    "env",
    "save_profile",
}
REQUIRED_FIELDS = TITLE_FIELDS - {"id", "title"}
REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
DEFAULT_MANIFEST = REPO_ROOT / "config" / "arr-stack" / "launch" / "pc-titles.spec.json"


class ManifestError(Exception):
    """Entrada inválida o lectura imposible: se traduce a exit 1."""


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise ManifestError(message)


def _positive_int(value: object, field: str) -> int:
    _require(type(value) is int and value > 0, f"{field} debe ser entero positivo (recibido {value!r})")
    return value


def _text(value: object, field: str) -> str:
    _require(isinstance(value, str) and bool(value.strip()), f"{field} debe ser texto no vacío")
    return value


def _absolute_path(value: object, field: str) -> str:
    path = _text(value, field)
    _require(path.startswith("/"), f"{field} debe ser una ruta absoluta: {path!r}")
    _require(".." not in pathlib.PurePosixPath(path).parts, f"{field} contiene '..': {path!r}")
    _require(not any(char.isspace() for char in path), f"{field} contiene espacios: {path!r}")
    return path


def _validate_env(value: object) -> dict[str, str]:
    _require(isinstance(value, dict), "env debe ser un objeto")
    env = value
    _require(
        set(env) == ENV_KEYS,
        f"env debe declarar exactamente {sorted(ENV_KEYS)} (recibido {sorted(env)})",
    )
    for key in sorted(env):
        env[key] = _text(env[key], f"env.{key}")
        _require("\n" not in env[key] and "\r" not in env[key], f"env.{key} no puede tener saltos de línea")
    _require(
        env["PROTON_ENABLE_WAYLAND"] in {"0", "1"},
        "PROTON_ENABLE_WAYLAND es opt-in: sólo '0' (XWayland) o '1' (Wayland medido)",
    )
    return env


def load_manifest(path: pathlib.Path) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Lee y valida el manifest; devuelve (titles, provenance)."""
    try:
        raw = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise ManifestError(f"no se pudo leer el manifest {path}: {exc}") from exc
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ManifestError(f"JSON inválido en {path}: {exc}") from exc

    _require(isinstance(data, dict), "la raíz del manifest debe ser un objeto")
    _require(data.get("schema_version") == SCHEMA_VERSION, f"schema_version debe ser {SCHEMA_VERSION}")

    provenance = data.get("provenance")
    _require(isinstance(provenance, dict), "provenance debe ser un objeto")
    evidence = provenance.get("evidence")
    _require(evidence in {"synthetic", "measured"}, "provenance.evidence debe ser 'synthetic' o 'measured'")
    measured = provenance.get("measured")
    _require(isinstance(measured, bool), "provenance.measured debe ser booleano")
    if evidence == "synthetic":
        _require(not measured, "provenance: un fixture synthetic no puede declararse measured")
    else:
        _require(measured and bool(provenance.get("restore_proof")), "provenance: measured exige restore_proof")

    titles = data.get("titles")
    _require(isinstance(titles, list) and bool(titles), "titles debe ser una lista no vacía")
    seen_ids: set[str] = set()
    seen_igdb: set[int] = set()
    seen_appid: set[int] = set()
    checked: list[dict[str, Any]] = []
    for index, title in enumerate(titles):
        label = f"titles[{index}]"
        _require(isinstance(title, dict), f"{label} debe ser un objeto")
        missing = REQUIRED_FIELDS - set(title)
        _require(not missing, f"{label} faltan campos obligatorios: {sorted(missing)}")
        _require(set(title) == TITLE_FIELDS, f"{label} campos inválidos: {sorted(set(title) ^ TITLE_FIELDS)}")

        title_id = _text(title["id"], f"{label}.id")
        _require(title_id not in seen_ids, f"id duplicado: {title_id}")
        seen_ids.add(title_id)
        _text(title["title"], f"{label}.title")

        igdb_id = _positive_int(title["igdb_id"], f"{label}.igdb_id")
        appid = _positive_int(title["steam_appid"], f"{label}.steam_appid")
        _require(igdb_id not in seen_igdb, f"igdb_id duplicado: {igdb_id}")
        _require(appid not in seen_appid, f"steam_appid duplicado: {appid}")
        seen_igdb.add(igdb_id)
        seen_appid.add(appid)

        launcher = title["launcher"]
        _require(launcher in LAUNCHERS, f"{label}.launcher inválido: {launcher!r}")
        executable = _absolute_path(title["executable"], f"{label}.executable")
        compatdata = _absolute_path(title["compatdata"], f"{label}.compatdata")
        save_profile = _text(title["save_profile"], f"{label}.save_profile")
        _require(
            all(char.isalnum() or char in "._-" for char in save_profile),
            f"{label}.save_profile debe ser un nombre de perfil, no una ruta: {save_profile!r}",
        )

        checked.append(
            {
                "id": title_id,
                "title": title["title"],
                "igdb_id": igdb_id,
                "steam_appid": appid,
                "launcher": launcher,
                "executable": executable,
                "compatdata": compatdata,
                "env": _validate_env(title["env"]),
                "save_profile": save_profile,
            }
        )
    return checked, provenance


def build_plan(
    titles: list[dict[str, Any]], provenance: dict[str, Any], manifest_path: pathlib.Path
) -> list[tuple[str, str]]:
    """Nombre de archivo y contenido canónico de cada descriptor."""
    plan: list[tuple[str, str]] = []
    for title in titles:
        descriptor = {
            "schema_version": SCHEMA_VERSION,
            "source_manifest": manifest_path.name,
            "evidence": provenance["evidence"],
            **title,
        }
        payload = json.dumps(descriptor, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
        plan.append((f"steam-{title['steam_appid']}.json", payload))
    return plan


def _atomic_write(target: pathlib.Path, payload: str) -> None:
    handle = tempfile.NamedTemporaryFile(
        mode="w",
        encoding="utf-8",
        dir=target.parent,
        prefix=".pc-launch-",
        suffix=".tmp",
        delete=False,
    )
    temporary = pathlib.Path(handle.name)
    try:
        with handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, target)
    except BaseException:
        temporary.unlink(missing_ok=True)
        raise


def do_dry_run(plan: list[tuple[str, str]], manifest: pathlib.Path) -> int:
    print(f"DRY-RUN manifest={manifest.name} titles={len(plan)}")
    for name, payload in plan:
        record = json.loads(payload)
        print(
            f"plan {name} launcher={record['launcher']} igdb_id={record['igdb_id']} "
            f"save_profile={record['save_profile']}"
        )
    print("SIN ESCRITURAS: sin red, sin descarga, sin lanzamiento")
    return EXIT_OK


def do_apply(plan: list[tuple[str, str]], state_dir: pathlib.Path) -> int:
    try:
        state_dir.mkdir(parents=True, exist_ok=True)
        written = unchanged = 0
        for name, payload in plan:
            target = state_dir / name
            current = target.read_text(encoding="utf-8") if target.exists() else None
            if current == payload:
                print(f"unchanged {name}")
                unchanged += 1
            else:
                _atomic_write(target, payload)
                print(f"write {name}")
                written += 1
        for name, payload in plan:
            actual = (state_dir / name).read_text(encoding="utf-8")
            _require(actual == payload, f"readback falló: {name}")
            print(f"readback {name} ok")
    except OSError as exc:
        raise ManifestError(f"error de estado en {state_dir}: {exc}") from exc
    print(f"RESULT applied={written} unchanged={unchanged} readback={len(plan)}")
    return EXIT_OK


def do_check(plan: list[tuple[str, str]], state_dir: pathlib.Path) -> int:
    drift = 0
    try:
        print(f"CHECK state={state_dir} titles={len(plan)}")
        for name, payload in plan:
            target = state_dir / name
            if not target.is_file():
                print(f"MISSING {name}")
                drift += 1
                continue
            if target.read_text(encoding="utf-8") != payload:
                print(f"DRIFT {name}")
                drift += 1
            else:
                print(f"ok {name}")
    except OSError as exc:
        raise ManifestError(f"error de lectura en {state_dir}: {exc}") from exc
    if drift:
        print(f"RESULT drift={drift}")
        return EXIT_DRIFT
    print(f"NO-DRIFT titles={len(plan)}")
    return EXIT_OK


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Aplica un manifest de lanzamiento PC como descriptores declarativos (sin UI ni red)."
    )
    parser.add_argument(
        "--manifest",
        type=pathlib.Path,
        default=DEFAULT_MANIFEST,
        help=f"manifest JSON a aplicar (default: {DEFAULT_MANIFEST})",
    )
    parser.add_argument("--state-dir", type=pathlib.Path, required=True, help="directorio de descriptores aplicados")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="imprimir el plan sin escribir")
    mode.add_argument("--check", action="store_true", help="sólo detectar desvío (exit 3)")
    args = parser.parse_args(argv)

    try:
        titles, provenance = load_manifest(args.manifest)
        plan = build_plan(titles, provenance, args.manifest)
        if provenance["evidence"] == "synthetic":
            print("SYNTHETIC fixture: entradas no medidas; no prueba admisión ni restore")
        if args.dry_run:
            return do_dry_run(plan, args.manifest)
        if args.check:
            return do_check(plan, args.state_dir)
        return do_apply(plan, args.state_dir)
    except ManifestError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return EXIT_INPUT


if __name__ == "__main__":
    sys.exit(main())
