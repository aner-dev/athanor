#!/usr/bin/env python3
"""Ingest one declarative podcast episode spec into the single ABS podcasts library.

Modes (exactly one is required):
  --check   validate the v1 spec and the podcast contract; no socket, no credential;
  --dry-run print the exact API plan; no socket, no credential;
  --apply   host-plane key, ensure the podcasts library exists, scan and resolve
            first (reuse an existing item), upload only when absent, patch
            metadata/language (validated collections become genres), scan and
            verify by readback.

The v1 validator, cover resolver and library-item shapes are reused from
abs-metadata-enrich.py; the multipart upload follows abs-batch-upload.py.
Neither reference script is modified. No library other than `podcasts` exists
in this lane. ABS 2.38 rejects collection POSTs for podcast libraries, so no
ABS collection object is created: the validated repo collections are
materialized as `metadata.genres` on the item.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import re
import sys
import uuid
from pathlib import Path
from urllib import error as url_error
from urllib import request as url_request

sys.dont_write_bytecode = True

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SPEC_DIR = Path(os.environ.get("SPOKEN_LIBRARY_ROOT", str(REPO_ROOT / "config" / "spoken-library" / "titles"))).expanduser()
DEFAULT_SCHEMA = REPO_ROOT / "config" / "spoken-library" / "schema" / "v1.schema.json"
DEFAULT_URL = "https://audiobookshelf.athanor.local"

LIBRARY_NAME = "podcasts"
LIBRARY_MEDIA_TYPE = "podcast"
LIBRARY_FOLDER = "/podcasts"
LANGUAGES = ("es", "en")
COVER_MODES = ("local_path", "repo_file")
MEDIA_FIELDS = ("title", "authors", "narrators", "series", "genres", "description",
                "isbn", "language")
NAME_OBJECT_FIELDS = ("authors", "series")
STRING_LIST_FIELDS = ("narrators", "genres")
ENV_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
# ABS sanitizes punctuation in titles: ':' becomes '-', runs can vary.
TITLE_SEPARATORS = re.compile(r"[\s:-]+")


def _load_reference():
    path = Path(__file__).with_name("abs-metadata-enrich.py")
    spec = importlib.util.spec_from_file_location("_podcast_abs_enrich_reference", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


REFERENCE = _load_reference()


class IngestError(Exception):
    """Fail-closed condition: no further API call is allowed."""


class AbsClient:
    """Small stdlib HTTP client; preview modes never construct it."""

    def __init__(self, base_url: str, token: str):
        self.base_url = base_url.rstrip("/")
        self._token = token

    def _headers(self) -> dict:
        return {"Authorization": "Bearer " + self._token,
                "Accept": "application/json"}

    def _send(self, req, method: str, path: str) -> bytes:
        try:
            with url_request.urlopen(req, timeout=120) as response:
                return response.read()
        except url_error.HTTPError as exc:
            raise IngestError(f"API {method} {path} failed: HTTP {exc.code}") from None
        except url_error.URLError:
            raise IngestError(f"API {method} {path} failed: transport error") from None

    def _json(self, method: str, path: str, payload: dict | None = None,
              allow_text: bool = False) -> dict:
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        headers = self._headers()
        if data is not None:
            headers["Content-Type"] = "application/json"
        req = url_request.Request(self.base_url + path, data=data,
                                  headers=headers, method=method)
        raw = self._send(req, method, path)
        if not raw:
            return {}
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            if allow_text:
                return {}
            raise IngestError(f"API {method} {path} returned a non-JSON body") from None

    def get(self, path: str) -> dict:
        return self._json("GET", path)

    def post_json(self, path: str, payload: dict | None = None,
                  allow_text: bool = False) -> dict:
        return self._json("POST", path, payload, allow_text=allow_text)

    def patch_json(self, path: str, payload: dict) -> dict:
        return self._json("PATCH", path, payload)

    def post_upload(self, path: str, fields: dict, file_path: Path) -> dict:
        """Multipart upload built in-process: no shell and no token in argv."""
        boundary = uuid.uuid4().hex
        parts = []
        for name, value in fields.items():
            parts.append(
                f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n'
                f"{value}\r\n".encode("utf-8"))
        parts.append(
            (f'--{boundary}\r\nContent-Disposition: form-data; name="0"; '
             f'filename="{file_path.name}"\r\n'
             'Content-Type: application/octet-stream\r\n\r\n').encode("utf-8"))
        parts.append(file_path.read_bytes())
        parts.append(f"\r\n--{boundary}--\r\n".encode("utf-8"))
        headers = self._headers()
        headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
        req = url_request.Request(self.base_url + path, data=b"".join(parts),
                                  headers=headers, method="POST")
        return _decode_maybe(self._send(req, "POST", path), "POST", path)


def _decode_maybe(raw: bytes, method: str, path: str) -> dict:
    """Upload endpoints answer with an empty or text body; ignore it."""
    if not raw:
        return {}
    try:
        value = json.loads(raw.decode("utf-8"))
        return value if isinstance(value, dict) else {}
    except (UnicodeDecodeError, json.JSONDecodeError):
        return {}


# ---------------------------------------------------------------------------
# Spec loading and the podcast contract
# ---------------------------------------------------------------------------

def load_spec(spec_dir: Path, slug: str, schema_path: Path) -> dict:
    if not slug or slug in (".", "..") or "/" in slug or "\\" in slug:
        raise IngestError("slug must be a single directory name")
    spec = REFERENCE.read_json(spec_dir / slug / "title.json")
    schema = REFERENCE.read_json(schema_path)
    REFERENCE.validate_document(spec, schema)
    if spec.get("library") != LIBRARY_NAME:
        raise IngestError("spec.library must be 'podcasts'")
    return spec


def _audio_path(value, repo_root: Path) -> Path:
    if not isinstance(value, str) or not value.strip():
        raise IngestError("paths entries must be non-empty strings")
    # Tilde expands to the invoking user's home so trial specs can point
    # at host-local audio without hard-coding one machine's username.
    raw = Path(value).expanduser()
    if ".." in raw.parts:
        raise IngestError("paths must not contain '..' segments")
    if raw.is_absolute():
        return raw.resolve()
    path = (repo_root / raw).resolve()
    try:
        path.relative_to(repo_root.resolve())
    except ValueError:
        raise IngestError("relative paths must stay inside the repo") from None
    return path


def validate_contract(spec: dict, repo_root: Path) -> dict:
    show = spec.get("show")
    if not isinstance(show, str) or not show.strip():
        raise IngestError("show is required (non-empty string)")

    metadata = spec["metadata"]
    language = metadata["language"]
    marker = metadata.get("_review_required")
    marked = isinstance(marker, dict) and marker.get("language") is True
    if language not in LANGUAGES and not (language == "und" and marked):
        raise IngestError("language must be one of es, en "
                          "(und requires metadata._review_required.language=true)")

    expected = {f"show:{show}", f"language:{language}"}
    declared = spec["collections"]
    if len(declared) != len(set(declared)):
        raise IngestError("collections must not contain duplicates")
    missing, extras = sorted(expected - set(declared)), sorted(set(declared) - expected)
    if missing:
        raise IngestError("collections must include " + ", ".join(missing))
    if extras:
        raise IngestError("collections must contain only show:<show> and language:<language>")

    provenance = spec["provenance"]
    if not provenance:
        raise IngestError("provenance must contain at least one entry")

    paths = [_audio_path(raw, repo_root) for raw in spec["paths"]]
    cover_path = REFERENCE.resolve_cover(spec, repo_root)
    return {"show": show, "language": language, "collections": list(declared),
            "paths": paths, "cover_path": cover_path}


def library_payload() -> dict:
    return {"name": LIBRARY_NAME, "folders": [{"fullPath": LIBRARY_FOLDER}],
            "mediaType": LIBRARY_MEDIA_TYPE}


def podcast_genres(spec: dict, contract: dict) -> list[str]:
    """Spec genres first, then validated collections; dedupe in order."""
    result = []
    for genre in [*list(spec["metadata"].get("genres") or []), *contract["collections"]]:
        if genre not in result:
            result.append(genre)
    return result


def desired_media(spec: dict, contract: dict) -> dict:
    metadata = spec["metadata"]
    skipped = REFERENCE.review_fields(metadata)
    result = {}
    for field in MEDIA_FIELDS:
        if field in skipped:
            continue
        value = metadata.get(field)
        if field == "genres":
            value = podcast_genres(spec, contract)
        elif field in NAME_OBJECT_FIELDS:
            if isinstance(value, str):
                value = [value]
            value = [{"name": name} for name in (value or [])]
        elif field in STRING_LIST_FIELDS:
            value = list(value or [])
        result[field] = value
    return result


def _comparable(value, field: str):
    if field in NAME_OBJECT_FIELDS:
        return [item.get("name") if isinstance(item, dict) else item
                for item in (value or [])]
    if field in STRING_LIST_FIELDS:
        return list(value or [])
    return value


def media_delta(desired: dict, item: dict) -> dict:
    current = ((item.get("media") or {}).get("metadata") or {})
    return {field: value for field, value in desired.items()
            if field not in current or _comparable(current[field], field)
            != _comparable(value, field)}


# ---------------------------------------------------------------------------
# Apply pipeline
# ---------------------------------------------------------------------------

def _library_parts(library: dict) -> tuple[str, str]:
    media_type = library.get("mediaType")
    if media_type != LIBRARY_MEDIA_TYPE:
        raise IngestError(f"library '{LIBRARY_NAME}' has mediaType '{media_type}'; "
                          f"expected '{LIBRARY_MEDIA_TYPE}'")
    folders = library.get("folders") or []
    if not library.get("id") or not folders or not folders[0].get("id"):
        raise IngestError(f"library '{LIBRARY_NAME}' has no usable id or folder")
    return str(library["id"]), str(folders[0]["id"])


def ensure_library(client) -> tuple[str, str, int]:
    libraries = (client.get("/api/libraries") or {}).get("libraries") or []
    matches = [library for library in libraries if library.get("name") == LIBRARY_NAME]
    if len(matches) > 1:
        raise IngestError(f"library match is not unique: {LIBRARY_NAME}")
    if matches:
        library_id, folder_id = _library_parts(matches[0])
        return library_id, folder_id, 0

    created = client.post_json("/api/libraries", library_payload())
    if not isinstance(created, dict) or created.get("name") != LIBRARY_NAME:
        libraries = (client.get("/api/libraries") or {}).get("libraries") or []
        matches = [library for library in libraries if library.get("name") == LIBRARY_NAME]
        if len(matches) != 1:
            raise IngestError("podcasts library creation could not be read back")
        created = matches[0]
    library_id, folder_id = _library_parts(created)
    return library_id, folder_id, 1


def normalized_title(value) -> str:
    """Casefold and fold ':'/'-'/whitespace runs into one comparable token."""
    return TITLE_SEPARATORS.sub(" ", str(value or "").casefold().strip())


def audio_filenames(item: dict) -> set[str]:
    """Audio basenames ABS reports in libraryFiles[].metadata.filename."""
    names = set()
    for audio_file in item.get("libraryFiles") or []:
        if not isinstance(audio_file, dict):
            continue
        metadata = audio_file.get("metadata")
        if isinstance(metadata, dict):
            filename = metadata.get("filename")
            if isinstance(filename, str) and filename.strip():
                names.add(Path(filename.strip()).name)
    return names


def resolve_item(client, library_id: str, spec: dict, paths: list,
                 *, allow_missing: bool = False) -> dict | None:
    """Reuse only when exactly one item matches by title, path or file name."""
    items = REFERENCE.library_items(client.get(f"/api/libraries/{library_id}/items"))
    title_key = normalized_title(spec["metadata"]["title"])
    basenames = {path.name for path in paths}
    matches = []
    for item in items:
        item_title = (((item.get("media") or {}).get("metadata") or {}).get("title") or "")
        item_name = Path(str(item.get("path") or "")).name
        if ((title_key and normalized_title(item_title) == title_key)
                or item_name in basenames
                or basenames & audio_filenames(item)):
            matches.append(item)
    if not matches and allow_missing:
        return None
    ids = {item.get("id") for item in matches}
    if len(ids) != 1:
        raise IngestError("uploaded item match is not unique; expected exactly one item")
    return matches[0]


def readback(client, library_id: str, item_id: str, language: str) -> tuple[int, int, str]:
    items = REFERENCE.library_items(client.get(f"/api/libraries/{library_id}/items"))
    matches = [item for item in items if item.get("id") == item_id]
    if len(matches) != 1:
        raise IngestError("readback failed: item not found exactly once in library listing")
    detail = client.get(f"/api/items/{item_id}") or {}
    metadata = ((detail.get("media") or {}).get("metadata") or {})
    if metadata.get("language") != language:
        raise IngestError(f"readback failed: language is {metadata.get('language')!r}, "
                          f"expected {language!r}")
    files = detail.get("libraryFiles") or ((detail.get("media") or {}).get("audioFiles") or [])
    if not files:
        raise IngestError("readback failed: no libraryFiles for the uploaded item")
    return len(matches), len(files), metadata.get("language")


def apply_spec(spec: dict, contract: dict, client) -> None:
    library_id, folder_id, created = ensure_library(client)
    print(f"apply: library={LIBRARY_NAME} id={library_id} "
          f"mediaType={LIBRARY_MEDIA_TYPE} created={created}", flush=True)

    # Probe before any write: a retry after a partial apply must not duplicate
    # items. A scan is required because ABS only lists newly uploaded audio
    # after one; an ambiguous match still fails closed.
    client.post_json(f"/api/libraries/{library_id}/scan", allow_text=True)
    item = resolve_item(client, library_id, spec, contract["paths"], allow_missing=True)
    if item is None:
        title = spec["metadata"]["title"]
        for path in contract["paths"]:
            if not path.is_file():
                raise IngestError(f"audio file not found: {path}")
            client.post_upload("/api/upload", {"title": title, "library": library_id,
                                               "folder": folder_id}, path)
        print(f"apply: uploaded={len(contract['paths'])}", flush=True)

        client.post_json(f"/api/libraries/{library_id}/scan", allow_text=True)
        item = resolve_item(client, library_id, spec, contract["paths"])
    else:
        print(f"apply: reused id={item['id']}", flush=True)
    item_id = item["id"]
    desired = desired_media(spec, contract)
    detail = client.get(f"/api/items/{item_id}") or item
    delta = media_delta(desired, detail)
    if delta:
        client.patch_json(f"/api/items/{item_id}/media", {"metadata": delta})
    print(f"apply: metadata={len(delta)}", flush=True)
    print(f"apply: genres={len(desired['genres'])}", flush=True)

    # Verify what was written: review-marked fields are deliberately absent
    # from the payload, so the readback expectation is the filtered
    # desired metadata, not the declared contract language.
    items, files, language = readback(client, library_id, item_id,
                                     desired.get("language"))
    print(f"apply: readback items={items} files={files} language={language}", flush=True)


# ---------------------------------------------------------------------------
# Preview output and CLI
# ---------------------------------------------------------------------------

def print_check(spec: dict, contract: dict) -> None:
    print(f"check: ok slug={contract['slug']} library={LIBRARY_NAME} "
          f"language={contract['language']} show={contract['show']} "
          f"collections={len(contract['collections'])} paths={len(contract['paths'])} "
          f"cover={spec['cover']['mode']} provenance={len(spec['provenance'])}")
    print("check: socket-free; credential-free")


def print_dry_run(spec: dict, contract: dict) -> None:
    print("dry-run: socket-free; credential-free")
    print(f"plan: ensure-library POST /api/libraries "
          f"{json.dumps(library_payload(), sort_keys=True)}")
    print("plan: pre-upload scan POST /api/libraries/<library_id>/scan")
    print("plan: pre-upload resolve GET /api/libraries/<library_id>/items ; "
          "reuse exactly one match, otherwise upload")
    for path in contract["paths"]:
        print(f"plan: upload POST /api/upload file={path.name} folder=<folder> "
              f"library=<library_id> title={spec['metadata']['title']} "
              "; only when no existing item matches")
    print("plan: scan POST /api/libraries/<library_id>/scan ; only after an upload")
    print("plan: resolve GET /api/libraries/<library_id>/items ; GET /api/items/<item_id> "
          "; only after an upload")
    payload = json.dumps({"metadata": desired_media(spec, contract)},
                         ensure_ascii=False, sort_keys=True)
    print(f"plan: metadata PATCH /api/items/<item_id>/media {payload}")
    print("plan: readback GET /api/libraries/<library_id>/items ; GET /api/items/<item_id>")
    print("dry-run: nothing sent")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="podcast-abs-ingest", description=__doc__.splitlines()[0])
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true",
                       help="validate v1 and the podcast contract; no socket, no credential")
    group.add_argument("--dry-run", action="store_true",
                       help="print the exact API plan; no socket, no credential")
    group.add_argument("--apply", action="store_true",
                       help="ensure the podcasts library, reuse or upload an item, "
                            "patch, scan and read back")
    parser.add_argument("--spec-dir", type=Path, default=DEFAULT_SPEC_DIR,
                        help="root of config/spoken-library/titles")
    parser.add_argument("--slug", required=True, help="title directory below --spec-dir")
    parser.add_argument("--library", default=LIBRARY_NAME,
                        help=f"must be exactly '{LIBRARY_NAME}'")
    parser.add_argument("--abs-url", default=None, help="Audiobookshelf base URL")
    parser.add_argument("--abs-key-env", default="ABS_API_KEY",
                        help="environment variable name holding the host-plane key")
    return parser


def main(argv=None, client_factory=None, env=None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.library != LIBRARY_NAME:
        parser.error(f"--library must be exactly '{LIBRARY_NAME}' (no per-language libraries)")
    if not ENV_NAME.fullmatch(args.abs_key_env):
        parser.error("--abs-key-env must be a shell environment variable name")
    base_url = (args.abs_url or (env if env is not None else os.environ).get("ABS_URL")
                or DEFAULT_URL).rstrip("/")
    if not base_url.startswith(("http://", "https://")):
        parser.error("--abs-url must start with http:// or https://")
    spec_dir = args.spec_dir if args.spec_dir.is_absolute() else Path.cwd() / args.spec_dir
    mode = "check" if args.check else "dry" if args.dry_run else "apply"
    env = os.environ if env is None else env

    try:
        spec = load_spec(spec_dir, args.slug, DEFAULT_SCHEMA)
        contract = validate_contract(spec, REPO_ROOT)
        contract["slug"] = args.slug
        if mode == "check":
            print_check(spec, contract)
            return 0
        if mode == "dry":
            print_dry_run(spec, contract)
            return 0

        # Fail before any client is built: a rejected apply has no API effect.
        for path in contract["paths"]:
            if not path.is_file():
                raise IngestError(f"audio file not found: {path}")

        token = env.get(args.abs_key_env)
        if not token:
            print(f"podcast-abs-ingest: {args.abs_key_env} is not set "
                  "(apply requires a host-plane key)", file=sys.stderr)
            return 2
        client = (client_factory or AbsClient)(base_url, token)
        apply_spec(spec, contract, client)
        return 0
    except (IngestError, REFERENCE.SpecError, OSError, ValueError, TypeError) as exc:
        print(f"podcast-abs-ingest: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
