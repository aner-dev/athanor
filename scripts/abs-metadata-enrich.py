#!/usr/bin/env python3
"""Apply one declarative spoken-library title spec to Audiobookshelf.

Design contract (odd/tasks/abs-metadata-enrichment.md T2/T3/T5):
  --check   schema + cover resolution + declared-field counts, no socket;
  --dry-run exact payloads and target URLs, no socket, no credential;
  --apply   host-plane token, read-only GETs first, compare before write,
            second GET readback, counts only on stdout.

Stdlib only. The bearer credential comes from ABS_API_KEY in the environment,
with legacy ABS_TOKEN accepted as a fallback: never a CLI argument, never
logged and never included in an error message.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import mimetypes
import os
import sys
import uuid
from pathlib import Path
from urllib import error as url_error
from urllib import request as url_request

REPO_ROOT = Path(__file__).resolve().parents[1]
SPOKEN_ENV = "SPOKEN_LIBRARY_ROOT"


def titles_root(env=None) -> Path:
    """Private titles root with fallback to the public fixture dir.

    Set SPOKEN_LIBRARY_ROOT to the private titles root (upstream:sysadmin
    data/spoken-library/titles) to work against the real specs; unset keeps
    the synthetic public fixture."""
    env = os.environ if env is None else env
    configured = (env or {}).get(SPOKEN_ENV)
    if configured:
        return Path(configured).expanduser()
    return REPO_ROOT / "config" / "spoken-library" / "titles"


DEFAULT_SPEC = REPO_ROOT / "config" / "spoken-library" / "titles" / "tao-te-king" / "title.json"
DEFAULT_SCHEMA = REPO_ROOT / "config" / "spoken-library" / "schema" / "v1.schema.json"
DEFAULT_URL = "https://audiobookshelf.athanor.local"

COVER_MODES = ("local_path", "repo_file")
MEDIA_FIELDS = ("title", "authors", "narrators", "series", "genres", "description",
                "isbn", "language")
NAME_OBJECT_FIELDS = ("authors", "series")
STRING_LIST_FIELDS = ("narrators", "genres")


class SpecError(Exception):
    """Fail-closed condition: bad data, ambiguous match or failed verification."""


class AbsClient:
    """Small injectable HTTP client. Preview modes never construct it."""

    def __init__(self, base_url: str, token: str):
        self.base_url = base_url.rstrip("/")
        self._token = token

    def _url(self, path: str) -> str:
        return self.base_url + path

    def _headers(self) -> dict:
        # The token is only ever placed on the outgoing request object.
        return {"Authorization": "Bearer " + self._token, "Accept": "application/json"}

    def _send(self, req, method: str, path: str) -> dict:
        try:
            with url_request.urlopen(req, timeout=30) as response:
                raw = response.read()
        except url_error.HTTPError as exc:
            raise SpecError(f"API {method} {path} failed: HTTP {exc.code}") from None
        except url_error.URLError:
            raise SpecError(f"API {method} {path} failed: transport error") from None
        if not raw:
            return {}
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise SpecError(f"API {method} {path} returned a non-JSON body") from None

    def _send_binary(self, req, method: str, path: str) -> bytes | None:
        try:
            with url_request.urlopen(req, timeout=30) as response:
                return response.read()
        except url_error.HTTPError as exc:
            if exc.code == 404:
                return None
            raise SpecError(f"API {method} {path} failed: HTTP {exc.code}") from None
        except url_error.URLError:
            raise SpecError(f"API {method} {path} failed: transport error") from None

    def _json_request(self, method: str, path: str, payload: dict | None = None) -> dict:
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        headers = self._headers()
        if data is not None:
            headers["Content-Type"] = "application/json"
        req = url_request.Request(self._url(path), data=data, headers=headers, method=method)
        return self._send(req, method, path)

    def get(self, path: str) -> dict:
        return self._json_request("GET", path)

    def get_cover_bytes(self, path: str) -> bytes | None:
        """GET the current cover bytes; a 404 means the item has no cover."""
        headers = self._headers()
        headers["Accept"] = "application/octet-stream"
        req = url_request.Request(self._url(path), headers=headers, method="GET")
        return self._send_binary(req, "GET", path)

    def patch_json(self, path: str, payload: dict) -> dict:
        return self._json_request("PATCH", path, payload)

    def post_json(self, path: str, payload: dict) -> dict:
        return self._json_request("POST", path, payload)

    def post_cover_file(self, path: str, file_path: Path) -> dict:
        """POST the cover as multipart/form-data with the field name `cover`."""
        boundary = uuid.uuid4().hex
        filename = Path(file_path).name
        content_type = mimetypes.guess_type(filename)[0] or "application/octet-stream"
        body = b"".join([
            f"--{boundary}\r\n".encode("ascii"),
            f'Content-Disposition: form-data; name="cover"; filename="{filename}"\r\n'.encode("utf-8"),
            f"Content-Type: {content_type}\r\n\r\n".encode("ascii"),
            Path(file_path).read_bytes(),
            b"\r\n",
            f"--{boundary}--\r\n".encode("ascii"),
        ])
        headers = self._headers()
        headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
        req = url_request.Request(self._url(path), data=body, headers=headers, method="POST")
        return self._send(req, "POST", path)

    def delete(self, path: str) -> dict:
        return self._json_request("DELETE", path)


# ---------------------------------------------------------------------------
# Schema validation (the subset of JSON Schema 2020-12 used by v1.schema.json)
# ---------------------------------------------------------------------------

def _type_matches(value, expected: str) -> bool:
    checks = {
        "object": lambda v: isinstance(v, dict),
        "array": lambda v: isinstance(v, list),
        "string": lambda v: isinstance(v, str),
        "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
        "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
        "boolean": lambda v: isinstance(v, bool),
        "null": lambda v: v is None,
    }
    return checks[expected](value)


def _validate_node(value, schema: dict, path: str, errors: list) -> None:
    expected = schema.get("type")
    if expected is not None:
        accepted = expected if isinstance(expected, list) else [expected]
        if not any(_type_matches(value, item) for item in accepted):
            errors.append(f"{path}: expected {' or '.join(accepted)}")
            return

    if "const" in schema and value != schema["const"]:
        errors.append(f"{path}: expected {json.dumps(schema['const'])}")
    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{path}: expected one of {json.dumps(schema['enum'])}")
    if isinstance(value, str) and len(value) < schema.get("minLength", 0):
        errors.append(f"{path}: shorter than minLength")
    if isinstance(value, list) and len(value) < schema.get("minItems", 0):
        errors.append(f"{path}: fewer than minItems")

    if isinstance(value, dict):
        properties = schema.get("properties", {})
        for key in schema.get("required", []):
            if key not in value:
                errors.append(f"{path}.{key}: required")
        for key, subschema in properties.items():
            if key in value:
                _validate_node(value[key], subschema, f"{path}.{key}", errors)
        additional = schema.get("additionalProperties", True)
        if additional is False:
            for key in value:
                if key not in properties:
                    errors.append(f"{path}.{key}: additional property not allowed")
        elif isinstance(additional, dict):
            for key in value:
                if key not in properties:
                    _validate_node(value[key], additional, f"{path}.{key}", errors)

    if isinstance(value, list) and "items" in schema:
        for index, item in enumerate(value):
            _validate_node(item, schema["items"], f"{path}[{index}]", errors)


def validate_document(document, schema: dict) -> list:
    """Raise SpecError with every violation path; never echo field values."""
    errors: list = []
    _validate_node(document, schema, "$", errors)
    if errors:
        raise SpecError("schema violation: " + "; ".join(errors))
    return []


def read_json(path) -> dict:
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise SpecError(f"cannot read JSON data at {path}: {type(exc).__name__}") from None


def load_spec(spec_path, schema_path) -> dict:
    schema = read_json(schema_path)
    if not isinstance(schema, dict):
        raise SpecError("schema root must be an object")
    spec = read_json(spec_path)
    validate_document(spec, schema)
    return spec


# ---------------------------------------------------------------------------
# Local spec -> API payload translation
# ---------------------------------------------------------------------------

def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def resolve_cover(spec: dict, repo_root: Path = REPO_ROOT, env=None) -> Path:
    """Resolve the declared cover path; a missing file is a hard failure."""
    cover = spec.get("cover") or {}
    mode = cover.get("mode")
    if mode not in COVER_MODES:
        raise SpecError(f"cover.mode must be one of {', '.join(COVER_MODES)}")
    value = cover.get("value")
    if not isinstance(value, str) or not value:
        raise SpecError("cover.value must be a non-empty string")

    root = repo_root.resolve()
    if mode == "repo_file":
        if Path(value).is_absolute():
            raise SpecError("cover.value for repo_file must be repository-relative")
        path = (root / value).resolve()
        try:
            path.relative_to(root)
        except ValueError:
            raise SpecError("cover.value for repo_file must stay inside the repo") from None
        if not path.is_file():
            mapped = _map_private_cover(value, env)
            if mapped is not None:
                return mapped
        if not path.is_file():
            raise SpecError(f"cover file not found for {mode}: {path}")
        return path
    path = Path(value)
    if not path.is_absolute():
        path = root / path
    path = path.resolve()

    if not path.is_file():
        raise SpecError(f"cover file not found for {mode}: {path}")
    return path


def _map_private_cover(value: str, env=None) -> Path | None:
    """Map a legacy repo-relative cover value into SPOKEN_LIBRARY_ROOT.

    Private specs copied verbatim still carry
    `config/spoken-library/titles/<slug>/cover.jpg`; resolve the trailing
    `<slug>/cover.jpg` against the private titles root when set. The result
    must stay contained in that root; anything escaping it is rejected."""
    env = os.environ if env is None else env
    configured = (env or {}).get(SPOKEN_ENV)
    if not configured:
        return None
    base = Path(configured).expanduser().resolve()
    marker = "config/spoken-library/titles/"
    remainder = value.split(marker, 1)[1] if marker in value else value
    candidate = (base / remainder).resolve()
    try:
        candidate.relative_to(base)
    except ValueError:
        return None
    return candidate if candidate.is_file() else None


def is_synthetic_fixture(spec: dict) -> bool:
    """The public synthetic fixture must never be applied to live items."""
    if str((spec.get("identity") or {}).get("p0", "")).startswith("synthetic:"):
        return True
    return any(isinstance(entry, dict) and entry.get("role") == "synthetic-fixture"
               for entry in (spec.get("provenance") or []))


def review_fields(metadata: dict) -> set:
    marker = metadata.get("_review_required", {})
    if marker is True:
        return set(MEDIA_FIELDS)
    if isinstance(marker, dict):
        return {field for field, flag in marker.items() if flag}
    return set()


def _names(value) -> list:
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        return [value["name"]] if value.get("name") else []
    if isinstance(value, list):
        result = []
        for item in value:
            result.extend(_names(item))
        return result
    return []


def desired_media(spec: dict) -> dict:
    """Build the /media payload. ABS creates authors/series from {name} objects."""
    metadata = spec.get("metadata") or {}
    skipped = review_fields(metadata)
    result = {}
    for field in MEDIA_FIELDS:
        if field in skipped:
            continue
        value = metadata.get(field)
        if field in NAME_OBJECT_FIELDS:
            value = [{"name": name} for name in _names(value)]
        elif field in STRING_LIST_FIELDS:
            value = list(value or [])
        result[field] = value
    return result


def _comparable(value, field: str):
    if field in NAME_OBJECT_FIELDS:
        return _names(value)
    if field in STRING_LIST_FIELDS:
        return list(value or [])
    return value


def media_delta(desired: dict, item: dict) -> dict:
    """Only fields that actually differ; an absent key counts as a change."""
    current = ((item.get("media") or {}).get("metadata") or {})
    return {
        field: value for field, value in desired.items()
        if field not in current
        or _comparable(current[field], field) != _comparable(value, field)
    }


def item_endpoint(library_id: str) -> str:
    return f"/api/libraries/{library_id}/items"


def library_items(payload: dict) -> list:
    """Accept both ABS library-item response shapes.

    Live v2.38.0 returns `results`; older fixtures and some endpoints return
    `items`. Never guess a third shape.
    """
    value = (payload or {}).get("results")
    if value is None:
        value = (payload or {}).get("items")
    if value is None:
        return []
    if not isinstance(value, list):
        raise SpecError("library items response is not a list")
    return value


def resolve_library(client, name: str) -> str:
    libraries = (client.get("/api/libraries") or {}).get("libraries", [])
    matches = [library for library in libraries if library.get("name") == name]
    if len(matches) != 1:
        raise SpecError(
            f"ambiguous library match: expected exactly one library named '{name}', got {len(matches)}"
        )
    library_id = matches[0].get("id")
    if not library_id:
        raise SpecError("ambiguous library match: the library has no id")
    return library_id


def resolve_item(client, library_id: str, spec: dict) -> dict:
    items = library_items(client.get(item_endpoint(library_id)))
    paths = set(spec.get("paths") or [])
    title = (spec.get("metadata") or {}).get("title")
    matches = []
    for item in items:
        item_title = (((item.get("media") or {}).get("metadata") or {}).get("title") or "")
        if item.get("path") in paths or (title and item_title.casefold() == title.casefold()):
            matches.append(item)
    ids = {item.get("id") for item in matches}
    if len(ids) != 1:
        raise SpecError(
            f"ambiguous item match: expected exactly one item for the declared paths/title, got {len(ids)}"
        )
    return matches[0]


def _book_ids(collection: dict) -> set:
    return {
        book.get("id") if isinstance(book, dict) else book
        for book in (collection.get("books") or [])
    }


def apply_collections(client, item_id: str, declared: list, remove: bool,
                      library_id: str | None = None) -> tuple:
    """Add declared memberships only; DELETE is reserved for the explicit flag.

    ABS v2.38.0 CollectionController: create needs libraryId and a non-empty
    books[] of library item ids; add/remove use /book and /book/:bookId with
    the library item id, not /books or a bookId form field.
    """
    collections = (client.get("/api/collections") or {}).get("collections", [])
    by_name = {}
    for collection in collections:
        name = collection.get("name")
        if name in by_name:
            raise SpecError(f"ambiguous collection match: '{name}' is declared twice by ABS")
        by_name[name] = collection

    created = added = removed = 0
    for name in declared:
        collection = by_name.get(name)
        if collection is None:
            if not library_id:
                raise SpecError("collection creation needs the resolved library id")
            created_collection = client.post_json(
                "/api/collections",
                {"name": name, "libraryId": library_id, "books": [item_id]})
            created += 1
            # ABS returns the created collection with its books. Fall back to a
            # fresh list for clients that return an empty body.
            collection = created_collection if isinstance(created_collection, dict) else None
            if collection is None or collection.get("name") != name:
                collections = (client.get("/api/collections") or {}).get("collections", [])
                by_name = {item.get("name"): item for item in collections}
                collection = by_name.get(name)
            if collection is None:
                raise SpecError("collection creation could not be read back")
        if item_id not in _book_ids(collection):
            client.post_json(f"/api/collections/{collection['id']}/book", {"id": item_id})
            added += 1

    if remove:
        for collection in collections:
            if collection.get("name") in declared:
                continue
            if item_id in _book_ids(collection):
                client.delete(f"/api/collections/{collection['id']}/book/{item_id}")
                removed += 1
    return created, added, removed


COVER_STATE_ENV = "ABS_ENRICH_STATE"


def cover_state_path(env=None) -> Path:
    """Host-side state for covers ABS re-encoded after upload."""
    env = env or {}
    configured = env.get(COVER_STATE_ENV)
    if configured:
        return Path(configured).expanduser()
    root = env.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")
    return Path(root) / "spoken-library" / "cover-applied.json"


def load_cover_state(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def save_cover_state(path: Path, state: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2, sort_keys=True), encoding="utf-8")
    tmp.replace(path)


def _looks_like_image(data: bytes) -> bool:
    """ABS transcodes covers; assert a served image, not byte identity."""
    if len(data) < 1024:
        return False
    return (data.startswith(b"\xff\xd8\xff")
            or data.startswith(b"\x89PNG\r\n\x1a\n")
            or (data[:4] == b"RIFF" and data[8:12] == b"WEBP"))


def apply_cover(client, item_id: str, spec: dict, cover_path: Path, item: dict,
                state: dict, state_path: Path) -> tuple:
    """Write on hash drift; verify by a served image (ABS may re-encode)."""
    cover = spec.get("cover") or {}
    if cover.get("_review_required"):
        return "review-required", False
    path = f"/api/items/{item_id}/cover"
    desired_hash = _sha256(cover_path.read_bytes())
    current = client.get_cover_bytes(path)
    marker = state.get(item_id) or {}
    same_source = (marker.get("sha256") == desired_hash
                   and marker.get("cover") == cover.get("value"))
    if same_source and current is not None and _looks_like_image(current):
        return "unchanged", False
    if current is not None and _sha256(current) == desired_hash:
        return "unchanged", False
    if cover["mode"] == "local_path":
        client.patch_json(path, {"cover": str(cover_path)})
    else:
        client.post_cover_file(path, cover_path)
    written = client.get_cover_bytes(path)
    if written is None or not _looks_like_image(written):
        raise SpecError(f"readback failed: item {item_id} does not serve a valid cover image")
    state[item_id] = {"sha256": desired_hash, "cover": cover.get("value")}
    save_cover_state(state_path, state)
    return "updated", True


def apply_spec(spec: dict, client, cover_path: Path, remove: bool = False,
               state_path: Path | None = None) -> dict:
    state_path = state_path or cover_state_path()
    state = load_cover_state(state_path)
    desired = desired_media(spec)
    library_id = resolve_library(client, spec["library"])
    endpoint = item_endpoint(library_id)
    item = resolve_item(client, library_id, spec)
    item_id = item["id"]
    # The library list is minified and omits authors/narrators; compare against
    # the item detail endpoint, which is also the readback surface.
    current = client.get(f"/api/items/{item_id}") or item

    delta = media_delta(desired, current)
    if delta:
        client.patch_json(f"/api/items/{item_id}/media", {"metadata": delta})

    cover_state, cover_written = apply_cover(
        client, item_id, spec, cover_path, current, state, state_path)
    created, added, removed = apply_collections(
        client, item_id, list(spec.get("collections") or []), remove,
        library_id=library_id)

    # Verify by effect through the same public interface used for the lookup.
    verified = client.get(f"/api/items/{item_id}")
    if not verified or not verified.get("id"):
        raise SpecError("readback failed: the item disappeared")
    remaining = media_delta(desired, verified)
    if remaining:
        raise SpecError(f"readback failed: {len(remaining)} metadata field(s) still differ")

    return {
        "updated": len(delta) + int(cover_written) + created + added + removed,
        "unchanged": len(desired) - len(delta),
        "cover_state": cover_state,
        "collections_created": created,
        "collections_added": added,
        "collections_removed": removed,
    }


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Apply a declarative spoken-library title spec to Audiobookshelf")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true",
                       help="validate schema and cover, print the drift plan, no socket")
    group.add_argument("--dry-run", action="store_true",
                       help="print exact payloads and target URLs, no socket")
    group.add_argument("--apply", action="store_true",
                       help="compare and write through the API (default mode)")
    parser.add_argument("--title", default=str(DEFAULT_SPEC), help="title spec JSON path")
    parser.add_argument("--schema", default=str(DEFAULT_SCHEMA), help="JSON Schema path")
    parser.add_argument("--url", default=None, help="Audiobookshelf base URL")
    parser.add_argument("--remove-collections", action="store_true",
                        help="apply only: remove undeclared collection memberships")
    return parser


def print_check(spec: dict, desired: dict, cover_path: Path) -> None:
    cover_state = "review-required" if (spec["cover"].get("_review_required")) else "planned"
    print(f"check: schema ok; cover resolved ({cover_state}: {cover_path.name}); "
          f"drift plan: {len(desired)} metadata field(s), 1 cover descriptor, "
          f"{len(spec.get('collections') or [])} collection(s)")


def print_dry_run(spec: dict, base_url: str, desired: dict, cover_path: Path) -> None:
    print("== DRY RUN (no socket is opened, no credential is read) ==")
    print(f"target: {base_url}")
    print(f"GET {base_url}/api/libraries")
    print(f"GET {base_url}/api/libraries/<library_id>/items")
    print("PATCH /api/items/<item_id>/media")
    print(f"URL: {base_url}/api/items/<item_id>/media")
    print(json.dumps({"metadata": desired}, ensure_ascii=False))

    cover = spec["cover"]
    if cover.get("_review_required"):
        print("cover: review-required (no write)")
    elif cover["mode"] == "local_path":
        print("PATCH /api/items/<item_id>/cover")
        print(f"URL: {base_url}/api/items/<item_id>/cover")
        print(json.dumps({"cover": str(cover_path)}, ensure_ascii=False))
    else:
        print("POST /api/items/<item_id>/cover (multipart/form-data)")
        print(f"URL: {base_url}/api/items/<item_id>/cover")
        print(json.dumps({"form_field": "cover", "filename": cover_path.name,
                          "path": str(cover_path)}, ensure_ascii=False))

    for name in spec.get("collections") or []:
        print("POST /api/collections")
        print(f"URL: {base_url}/api/collections")
        print(json.dumps({"name": name, "libraryId": "<library_id>",
                          "books": ["<item_id>"]}, ensure_ascii=False))
        print("POST /api/collections/<collection_id>/book")
        print(f"URL: {base_url}/api/collections/<collection_id>/book")
        print(json.dumps({"id": "<item_id>"}, ensure_ascii=False))
    print("drift plan only: nothing was sent")


def main(argv=None, client_factory=None, env=None) -> int:
    args = build_parser().parse_args(argv)
    env = os.environ if env is None else env
    base_url = (args.url or env.get("ABS_URL") or DEFAULT_URL).rstrip("/")
    if not base_url.startswith(("http://", "https://")):
        print("abs-metadata-enrich: --url must start with http:// or https://", file=sys.stderr)
        return 2
    mode = "check" if args.check else "dry" if args.dry_run else "apply"

    try:
        title_path = args.title
        if title_path == str(DEFAULT_SPEC) and env.get(SPOKEN_ENV):
            private_tao = titles_root(env) / "tao-te-king" / "title.json"
            if private_tao.is_file():
                title_path = str(private_tao)
            else:
                raise SpecError(
                    "SPOKEN_LIBRARY_ROOT is set but holds no tao-te-king/title.json — "
                    "refusing to fall back to the public synthetic fixture")
        spec = load_spec(title_path, args.schema)
        if mode == "apply" and is_synthetic_fixture(spec):
            raise SpecError("refusing --apply of the public synthetic fixture; "
                            "point --title at a real spec")
        cover_path = resolve_cover(spec, REPO_ROOT, env)
        desired = desired_media(spec)
        if mode == "check":
            print_check(spec, desired, cover_path)
            return 0
        if mode == "dry":
            print_dry_run(spec, base_url, desired, cover_path)
            return 0

        token = env.get("ABS_API_KEY") or env.get("ABS_TOKEN") or ""
        if not token:
            raise SpecError("ABS_API_KEY (or legacy ABS_TOKEN) is not set — refusing apply; "
                            "read it from the host plane "
                            "(environment only, never argv, never printed)")
        factory = client_factory or AbsClient
        client = factory(base_url, token)
        result = apply_spec(spec, client, cover_path, args.remove_collections,
                            state_path=cover_state_path(env))
        print(f"apply: {result['updated']} updated / {result['unchanged']} unchanged / "
              f"cover {result['cover_state']} / collections "
              f"+{result['collections_created']} -{result['collections_removed']} / "
              f"readback ok")
        return 0
    except (SpecError, OSError, ValueError, TypeError) as exc:
        print(f"abs-metadata-enrich: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
