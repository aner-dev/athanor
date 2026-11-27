#!/usr/bin/env python3
"""rom-acquire.py — motor de adquisición de medios para la pata juegos.

Diseño agnóstico por adaptadores. El motor no sabe de dónde vienen los bytes:
sabe resolver un origen, transportarlos, verificarlos y **registrar la
procedencia** de su tenencia. La procedencia (clase de origen + quién la otorgó)
es un **registro opcional** del manifiesto, no un requisito de admisión: nunca
se rechaza un archivo por no declararla ni por declarar una clase desconocida.
Tampoco es un test criptográfico: ningún hash prueba autorización.

Contrato de adaptador (todos exponen las mismas dos operaciones):

    resolve(query) -> Candidate[]        # título/plataforma -> candidatos
    fetch(candidate) -> bytes + metadata # trae los bytes y su procedencia

Adaptadores implementados en esta versión:

    manual          un archivo que ya está en disco (tu NAS, un pendrive)
    url             una URL que **aporta el humano**; el motor no busca fuentes
    own_media       lectora óptica: volcado de un disco propio (cdrdao)
    purchase        instalador/archivo de una compra (GOG offline, Steam local)
    author_license  licencia explícita del autor (itch.io, dominio público,
                    homebrew)

Lo que este motor NO hace, por diseño y no por accidente: descubrir fuentes
no autorizadas para obras comerciales. Ver docs/guides/rom-acquisition.md §3.

Uso:
    rom-acquire.py admit --source-type purchase --grantor GOG   # ¿qué procedencia se registra?
    rom-acquire.py admit                                        # sin flags: registra 'manual'
    rom-acquire.py add --file x.cue --platform psx \\
        [--source-type own_media] [--grantor "disco propio"]
    rom-acquire.py fetch --url https://... --platform psx \\
        [--source-type author_license] [--grantor "itch.io:autor"]
    rom-acquire.py verify-manifest [--library DIR]
    rom-acquire.py convert --file x.cue --platform psx

Códigos de salida:
    0 ok · 2 uso inválido · 3 archivo ausente
    8 manifiesto inconsistente (falta archivo o hash no coincide)

El 7 no lo produce este motor: la única fuente deshabilitada por config es del
registry de SDRL (`SourceDisabled`, `scripts/sdrl.py`).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace

# --- Registro de procedencia ----------------------------------------------
# La clase de origen describe CÓMO se obtuvo un archivo; no decide si entra.
# No es derivable del contenido: dos archivos bit-idénticos pueden tener
# procedencias distintas, y por eso la procedencia se registra, no se adivina.
#
# ADMITTED es un catálogo **descriptivo** de clases conocidas (taxonomía para
# reportar), NO un mecanismo de enforcement: una clase ausente o desconocida se
# registra tal cual, con `manual` como defecto cuando no se declara ninguna.
ADMITTED = {
    "purchase": "licencia adquirida; grantor es el vendedor autorizado (Steam, GOG, itch.io)",
    "own_media": "copia de un soporte que poseés; grantor es el soporte original",
    "author_license": "licencia explícita del titular; grantor es el autor",
    "public_domain": "obra en dominio público; grantor es la norma o el archivo que lo declara",
    "manual": "archivo aportado a mano con procedencia declarada",
}
REFUSED_HINT = (
    "Origen no admitido. Pertenecer a la gate requiere poder nombrar QUIÉN te "
    "otorgó el derecho sobre el archivo. Si el grantor es un sitio de descarga "
    "que no es el titular ni su agente, no hay concesión que registrar."
)

DEFAULT_SOURCE_TYPE = "manual"

DEFAULT_LIBRARY = Path.home() / "roms"
MANIFEST_NAME = "manifest.jsonl"


def now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def provenance(source_type: str | None, grantor: str | None) -> tuple[str, str]:
    """Normaliza la procedencia que va al manifiesto.

    Sin clase declarada se registra `manual`; sin grantor se registra vacío.
    Una clase desconocida se conserva: informa más que borrarla.
    """
    recorded_type = (source_type or "").strip() or DEFAULT_SOURCE_TYPE
    return recorded_type, (grantor or "").strip()


def describe_provenance(source_type: str, grantor: str) -> str:
    detail = ADMITTED.get(source_type, "clase declarada fuera del catálogo descriptivo")
    return f"{source_type} / {grantor or 'sin grantor'} — {detail}"


def gate(source_type: str | None, grantor: str | None) -> tuple[bool, str]:
    """Compatibilidad de nombre: ya no admite ni rechaza, informa.

    Siempre devuelve (True, descripción de la procedencia registrada). El gate
    dejó de ser un requisito: no hay rama que devuelva False.
    """
    return True, describe_provenance(*provenance(source_type, grantor))


def append_manifest(library: Path, record: dict) -> Path:
    library.mkdir(parents=True, exist_ok=True)
    mf = library / MANIFEST_NAME
    with mf.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False, sort_keys=True) + "\n")
    return mf


def record_for(path: Path, platform: str, args, library: Path | None = None) -> dict:
    """Registra la ruta respecto de la biblioteca, no del cwd que la escribió."""
    source_type, grantor = provenance(getattr(args, "source_type", None), getattr(args, "grantor", None))
    root = library if library is not None else Path(getattr(args, "library", "."))
    root = Path(root).expanduser().resolve()
    absolute = path.expanduser().resolve()
    try:
        relpath = str(absolute.relative_to(root))
    except ValueError:
        relpath = str(absolute)
    return {
        "ts": now(),
        "platform": platform,
        "file": path.name,
        "relpath": relpath,
        "size": path.stat().st_size,
        "sha256": sha256_file(path),
        "source_type": source_type,
        "grantor": grantor,
        "ref": getattr(args, "ref", None),
        "origin_url": getattr(args, "url", None),
    }


def cmd_admit(args) -> int:
    _, reason = gate(args.source_type, args.grantor)
    print("PROCEDENCIA: " + reason)
    return 0


def recorded_path(library: Path, relpath: str) -> Path:
    """Resuelve un relpath contra la biblioteca, aceptando líneas legacy.

    Las entradas nuevas son relativas a la biblioteca; las viejas pueden ser
    absolutas o relativas al cwd que las escribió.
    """
    path = Path(relpath).expanduser()
    if path.is_absolute():
        return path
    in_library = library / path
    if in_library.is_file():
        return in_library
    return path


def source_provenance(library: Path, source: Path, platform: str) -> dict:
    """Devuelve la concesión registrada para los bytes que originan el CHD."""
    mf = library / MANIFEST_NAME
    if not mf.is_file():
        return {}
    target = source.expanduser().resolve()
    for line in mf.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            rec = json.loads(line)
        except json.JSONDecodeError:
            continue  # una línea corrupta no puede aportar procedencia
        if rec.get("platform") != platform:
            continue
        if recorded_path(library, rec.get("relpath", "")).resolve() == target:
            return rec
    return {}


def cmd_add(args) -> int:
    src = Path(args.file).expanduser()
    if not src.is_file():
        print(f"no existe: {src}", file=sys.stderr)
        return 3
    library = Path(args.library).expanduser()
    dest_dir = library / args.platform
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = dest_dir / src.name
    if dest.exists() and not args.force:
        print(f"ya existe {dest} (usá --force para sobrescribir)", file=sys.stderr)
        return 3
    if src.resolve() != dest.resolve():
        shutil.copy2(src, dest)
    rec = record_for(dest, args.platform, args, library)
    mf = append_manifest(library, rec)
    print(f"registrado {dest}")
    print(f"  sha256  {rec['sha256']}")
    print(f"  origen  {rec['source_type']} / {rec['grantor'] or 'sin grantor'}")
    print(f"  manifiesto {mf}")
    return 0


def cmd_fetch(args) -> int:
    """Trae bytes de una URL que aporta el humano. No resuelve fuentes."""
    if not args.url.lower().startswith(("https://", "http://")):
        print("--url debe ser http(s)://", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td) / (args.filename or Path(args.url).name or "download.bin")
        print(f"descargando {args.url}")
        with urllib.request.urlopen(args.url, timeout=args.timeout) as resp, tmp.open("wb") as out:
            shutil.copyfileobj(resp, out)
        args.file = str(tmp)
        args.force = True
        return cmd_add(args)


def cmd_convert(args) -> int:
    """Delega la conversión/verificación en ps1-ingest.sh (una sola verdad)."""
    script = Path(__file__).with_name("ps1-ingest.sh")
    if not script.is_file():
        print(f"falta {script}", file=sys.stderr)
        return 3
    library = Path(args.library).expanduser()
    out_dir = library / args.platform
    origin = source_provenance(library, Path(args.file), args.platform)
    source_type = (origin.get("source_type") or "").strip()
    grantor = (origin.get("grantor") or "").strip()
    if not source_type or not grantor:
        print(
            "RECHAZADO: convert exige procedencia registrada para el origen. "
            f"Registrá {args.file} con `add` antes de convertirlo "
            f"(manifiesto: {library / MANIFEST_NAME}). {REFUSED_HINT}",
            file=sys.stderr,
        )
        return 7
    cmd = ["bash", str(script), args.file, "--out", str(out_dir)]
    rc = subprocess.call(cmd)
    if rc != 0:
        return rc
    chd = out_dir / (Path(args.file).stem + ".chd")
    if not chd.is_file():
        return rc
    derived = SimpleNamespace(
        source_type=source_type,
        grantor=grantor,
        ref=origin.get("ref"),
        url=origin.get("origin_url"),
    )
    append_manifest(library, record_for(chd, args.platform, derived, library))
    return rc


def cmd_verify_manifest(args) -> int:
    library = Path(args.library).expanduser()
    mf = library / MANIFEST_NAME
    if not mf.is_file():
        print(f"no hay manifiesto en {mf}", file=sys.stderr)
        return 3
    bad = 0
    n = 0
    for line in mf.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        rec = json.loads(line)
        n += 1
        p = recorded_path(library, rec["relpath"])
        if not p.is_file():
            print(f"FALTA      {rec['file']}")
            bad += 1
            continue
        actual = sha256_file(p)
        if actual != rec["sha256"]:
            print(f"HASH DIF   {rec['file']}\n  esperado {rec['sha256']}\n  actual   {actual}")
            bad += 1
    print(f"{n} entradas · {bad} inconsistentes")
    return 8 if bad else 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="Motor de adquisición de medios (agnóstico por adaptadores).")
    sub = p.add_subparsers(dest="cmd", required=True)

    a = sub.add_parser("admit", help="reporta la procedencia que se registraría")
    a.add_argument("--source-type", help=f"clase de origen (defecto {DEFAULT_SOURCE_TYPE})")
    a.add_argument("--grantor")
    a.set_defaults(func=cmd_admit)

    def common(sp):
        sp.add_argument("--platform", required=True, help="slug de plataforma, ej. psx, ps2, gc")
        sp.add_argument("--source-type", help=f"clase de origen (defecto {DEFAULT_SOURCE_TYPE})")
        sp.add_argument("--grantor", help="quién otorgó el derecho; se registra si se declara")
        sp.add_argument("--ref", help="recibo/entrada de biblioteca/ítem declarado")
        sp.add_argument("--library", default=str(DEFAULT_LIBRARY))
        sp.add_argument("--force", action="store_true")

    ad = sub.add_parser("add", help="registra un archivo que ya está en disco")
    ad.add_argument("--file", required=True)
    common(ad)
    ad.set_defaults(func=cmd_add)

    fe = sub.add_parser("fetch", help="descarga de una URL aportada por el humano")
    fe.add_argument("--url", required=True)
    fe.add_argument("--filename")
    fe.add_argument("--timeout", type=int, default=120)
    common(fe)
    fe.set_defaults(func=cmd_fetch)

    co = sub.add_parser("convert", help="convierte y verifica (delega en ps1-ingest.sh)")
    co.add_argument("--file", required=True)
    co.add_argument("--platform", required=True)
    co.add_argument("--library", default=str(DEFAULT_LIBRARY))
    co.set_defaults(func=cmd_convert)

    vm = sub.add_parser("verify-manifest", help="comprueba existencia y hashes del manifiesto")
    vm.add_argument("--library", default=str(DEFAULT_LIBRARY))
    vm.set_defaults(func=cmd_verify_manifest)

    return p


def main() -> int:
    args = build_parser().parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
