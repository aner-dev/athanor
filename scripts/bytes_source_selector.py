#!/usr/bin/env python3
"""bytes_source_selector.py — selector de clases de fuente por título (T5, S4/S9).

Lee la política firmada por el operador (schema de T4) y reporta qué clases
existen y cuáles están habilitadas para un título. La clase Magnet/Torrenting
siempre es representable; habilitarla no recomienda ningún proveedor concreto.

Salida: sólo identificadores de clase, flags y el título. Nunca se emiten
endpoints, motivos, URLs, nombres de proveedor ni datos de conexión: la
selección es la salida observable del ideal point, no la existencia de un
tracker. Sin red, sin escritura y sin llamadas a ROMarr.
"""
from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path

DEFAULT_POLICY = "config/arr-stack/romarr/source-allowlist.json"
DEFAULT_VERIFIER_REF = "sdrl_dats.verify_file"
DEFAULT_MANIFEST_REF = "manifest.jsonl"

# Modelo cerrado de clases: ambas clases Magnet/Torrenting existen siempre,
# aunque la política las tenga deshabilitadas.
CLASS_IDS = (
    "own_media",
    "purchase",
    "author_license",
    "public_domain",
    "magnet",
    "torrent",
    "usenet",
    "plugin-id",
)

EXIT_OK = 0
EXIT_INPUT = 2
EXIT_DISABLED = 3

SOURCE_FIELDS = ("id", "class", "enabled", "capability", "endpoint", "reason", "seccomp")
TITLE_FIELDS = ("id", "title", "platform", "enabled_classes")
POLICY_FIELDS = ("seccomp_required", "allow_unsandboxed_plugins", "flaresolverr")


class PolicyError(Exception):
    """Política ausente o que no respeta el schema de T4."""


class SelectionError(Exception):
    """Título o clase desconocida para esa política."""


class DisabledClass(Exception):
    """La clase existe en el modelo pero no está habilitada para el título."""


class CandidateError(ValueError):
    """Referencia de identidad o manifiesto inválida para un candidato."""


@dataclass(frozen=True)
class SourceCandidate:
    """Candidato para el escritor: identidad DAT, nunca categoría de índice.

    No contiene endpoints, proveedores ni bytes: transporta la clase de fuente
    permitida por el operador y las referencias con que el escritor verificará
    la identidad y registrará el resultado.
    """

    title: str
    platform: str
    source_class: str
    dat_id: str
    verifier_ref: str
    manifest_ref: str


@dataclass(frozen=True)
class TitlePolicy:
    id: str
    title: str
    platform: str
    enabled_classes: tuple[str, ...]


@dataclass(frozen=True)
class Policy:
    titles: dict[str, TitlePolicy]
    class_enabled: dict[str, bool]


def _require_mapping(value, where: str) -> dict:
    if not isinstance(value, dict):
        raise PolicyError(f"{where} debe ser un objeto JSON")
    return value


def _require_text(container: dict, key: str, where: str) -> str:
    value = container.get(key)
    if not isinstance(value, str) or not value:
        raise PolicyError(f"{where}.{key} debe ser texto no vacío")
    return value


def _require_bool(container: dict, key: str, where: str) -> bool:
    value = container.get(key)
    if not isinstance(value, bool):
        raise PolicyError(f"{where}.{key} debe ser booleano")
    return value


def load_policy(path) -> Policy:
    """Carga y valida la política T4. Fail-closed: cualquier duda es exit 2."""
    policy_path = Path(path)
    try:
        raw = policy_path.read_text(encoding="utf-8")
    except OSError as exc:
        raise PolicyError(f"política no disponible: {policy_path}: {exc.strerror}") from exc
    except UnicodeError as exc:
        raise PolicyError(f"política no es UTF-8: {policy_path}") from exc
    try:
        document = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise PolicyError(f"JSON inválido en {policy_path}: línea {exc.lineno}") from exc

    document = _require_mapping(document, "política")
    version = document.get("version")
    if not isinstance(version, int) or isinstance(version, bool) or version != 1:
        raise PolicyError(f"versión de política no soportada: {version!r} (esperada 1)")
    _require_text(document, "description", "política")

    policy_block = _require_mapping(document.get("policy"), "política.policy")
    for key in POLICY_FIELDS:
        if key == "flaresolverr":
            _require_text(policy_block, key, "política.policy")
        else:
            _require_bool(policy_block, key, "política.policy")

    titles_raw = document.get("titles")
    if not isinstance(titles_raw, list) or not titles_raw:
        raise PolicyError("política.titles debe ser una lista no vacía")
    titles: dict[str, TitlePolicy] = {}
    for entry in titles_raw:
        item = _require_mapping(entry, "política.titles[]")
        for field in TITLE_FIELDS:
            if field not in item:
                raise PolicyError(f"política.titles[] sin campo {field}")
        title = _require_text(item, "title", "política.titles[]")
        _require_text(item, "id", "política.titles[]")
        _require_text(item, "platform", "política.titles[]")
        if title in titles:
            raise PolicyError(f"título duplicado en la política: {title}")
        enabled = item["enabled_classes"]
        if not isinstance(enabled, list) or not all(isinstance(c, str) for c in enabled):
            raise PolicyError(f"política.titles[{title!r}].enabled_classes debe ser lista de texto")
        if len(set(enabled)) != len(enabled):
            raise PolicyError(f"clases habilitadas duplicadas para {title}")
        unknown = [class_id for class_id in enabled if class_id not in CLASS_IDS]
        if unknown:
            raise PolicyError(f"clase desconocida para {title}: {unknown[0]}")
        titles[title] = TitlePolicy(
            id=item["id"],
            title=title,
            platform=item["platform"],
            enabled_classes=tuple(enabled),
        )

    sources_raw = document.get("sources")
    if not isinstance(sources_raw, list):
        raise PolicyError("política.sources debe ser una lista")
    class_enabled: dict[str, bool] = {}
    for entry in sources_raw:
        item = _require_mapping(entry, "política.sources[]")
        for field in SOURCE_FIELDS:
            if field not in item:
                raise PolicyError(f"política.sources[] sin campo {field}")
        class_id = item["class"]
        if class_id not in CLASS_IDS:
            raise PolicyError(f"clase de fuente desconocida en la política: {class_id}")
        # `id` is an opaque operator policy identifier; it need not equal `class`.
        if class_id in class_enabled:
            raise PolicyError(f"clase de fuente duplicada en la política: {class_id}")
        class_enabled[class_id] = _require_bool(item, "enabled", f"política.sources[{class_id}]")
        for field in ("capability", "endpoint", "reason"):
            _require_text(item, field, f"política.sources[{class_id}]")
        _require_bool(item, "seccomp", f"política.sources[{class_id}]")

    missing = [class_id for class_id in CLASS_IDS if class_id not in class_enabled]
    if missing:
        raise PolicyError(f"política incompleta; faltan clases: {', '.join(missing)}")
    return Policy(titles=titles, class_enabled=class_enabled)


def build_report(policy: Policy, title: str, source_class: str | None) -> dict:
    """Reporte observable: todas las clases, flags y la selección del operador."""
    entry = policy.titles.get(title)
    if entry is None:
        raise SelectionError(f"título desconocido en la política: {title}")

    enabled_for_title = [
        class_id
        for class_id in entry.enabled_classes
        if policy.class_enabled[class_id]
    ]
    report = {
        "title": entry.title,
        "platform": entry.platform,
        "enabled_classes": enabled_for_title,
        "classes": [
            {"class": class_id, "enabled": policy.class_enabled[class_id]}
            for class_id in CLASS_IDS
        ],
        "selected_class": None,
    }

    if source_class is not None:
        if source_class not in CLASS_IDS:
            raise SelectionError(f"clase de fuente desconocida: {source_class}")
        if source_class not in enabled_for_title:
            raise DisabledClass(
                f"clase {source_class!r} deshabilitada para {title!r}; sin recomendación de fuente"
            )
        report["selected_class"] = source_class
    return report


def build_candidate(
    policy: Policy,
    title: str,
    source_class: str,
    *,
    dat_id: str,
    verifier_ref: str = DEFAULT_VERIFIER_REF,
    manifest_ref: str = DEFAULT_MANIFEST_REF,
) -> SourceCandidate:
    """Devuelve un candidato inmutable; no imprime, escribe, consulta ni descarga.

    La identidad es del DAT (`dat_id`). No existe parámetro de categoría:
    las categorías Newznab/Torznab no identifican bytes. La política del
    operador decide qué clase puede producir un candidato.
    """
    if not isinstance(source_class, str) or not source_class:
        raise CandidateError("source_class debe ser texto no vacío")
    for name, value in (
        ("dat_id", dat_id),
        ("verifier_ref", verifier_ref),
        ("manifest_ref", manifest_ref),
    ):
        if not isinstance(value, str) or not value.strip():
            raise CandidateError(f"{name} debe ser texto no vacío")

    report = build_report(policy, title, source_class)
    entry = policy.titles[title]
    return SourceCandidate(
        title=entry.title,
        platform=entry.platform,
        source_class=report["selected_class"],
        dat_id=dat_id,
        verifier_ref=verifier_ref,
        manifest_ref=manifest_ref,
    )


def render_text(report: dict) -> str:
    lines = [
        f"Title: {report['title']}",
        f"Platform: {report['platform']}",
        "Enabled classes: " + (", ".join(report["enabled_classes"]) or "none"),
        "Classes:",
    ]
    lines += [
        f"  {entry['class']}: {'enabled' if entry['enabled'] else 'disabled'}"
        for entry in report["classes"]
    ]
    lines.append("Selected class: " + (report["selected_class"] or "none"))
    return "\n".join(lines) + "\n"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="bytes-source-selector",
        description="Selector de clases de fuente por título desde la política del operador",
    )
    commands = parser.add_subparsers(dest="command", required=True)
    select = commands.add_parser("select", help="selecciona clases para un título")
    select.add_argument("--title", required=True, help="título exacto declarado en la política")
    select.add_argument("--policy", default=DEFAULT_POLICY, help="archivo de política T4")
    select.add_argument("--class", dest="source_class", help="clase a seleccionar")
    select.add_argument("--format", choices=("json", "text"), default="json", help="formato de salida")
    args = parser.parse_args(argv)

    try:
        policy = load_policy(args.policy)
        report = build_report(policy, args.title, args.source_class)
    except (PolicyError, SelectionError) as exc:
        print(f"bytes-source-selector: {exc}", file=sys.stderr)
        return EXIT_INPUT
    except DisabledClass as exc:
        print(f"bytes-source-selector: {exc}", file=sys.stderr)
        return EXIT_DISABLED

    output = json.dumps(report, indent=2, ensure_ascii=False) + "\n"
    print(render_text(report) if args.format == "text" else output)
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
