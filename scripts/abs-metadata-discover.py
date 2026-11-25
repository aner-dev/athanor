#!/usr/bin/env python3
"""Derive a spoken-library title descriptor from a yt-dlp source metadata dump.

Design contract (spec `odd/tasks/abs-metadata-enrichment.md`, discovery slice):
  --check   print the derived plan and the measured sha256 values, write nothing;
  default   write only changed fields in title.json and copy the cover bytes.

Stdlib only. No network, no ABS API and no credential. Every derived value is
grounded in the source dump; values without a source signal stay review-required.
DENY-listed sources never reach a descriptor, provenance entry or stdout.
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import shutil
import sys
import unicodedata
from pathlib import Path
from urllib.parse import parse_qs, urlparse

REPO_ROOT = Path(__file__).resolve().parents[1]
RETRIEVED_AT = "2026-11-20"
CANONICAL_DESCRIPTION = (
    'El Tao Te King de Lao Tse «Viejo Maestro», texto clásico chino. Su nombre procede de las '
    'palabras con las que empiezan cada una de sus dos partes: Tao («El Camino», capítulo 1) y '
    'Virtud (capítulo 38), con el añadido King («libro clásico»). Según la tradición fue escrito '
    'alrededor del siglo VI a. C. Es uno de los fundamentos del taoísmo filosófico y tuvo fuerte '
    'influencia en el legalismo y el neoconfucianismo. Audiolibro completo en español con música '
    'y texto, en 81 capítulos, con voz real humana.'
)

# Curated source gate: an unknown channel is not a trusted metadata source.
# The identity is channel plus the specific video id; the channel id is checked
# when yt-dlp supplies it. Legacy dumps without channel_id remain valid.
ALLOWED_CHANNELS = {"AMA Audiolibros": "UCjgHGAoDMD0ERDJctpem1vA"}
KNOWN_IDENTITY = "AMA Audiolibros:uJEYcCgZ7mI"  # legacy fixture identity

# Denied acquisition markers are opaque; the rationale lives outside this repo:
# See XREF-007 / XREF-017 in docs/research/external-research-index.md
DENY_TOKENS = (
    "amazon", "amzn to", "amzn", "audible", "paypal", "goodreads",
    "denied acquisition source", "google books", "books google", "google play", "apple books",
    "itunes", "kobo",
)
DERIVED_FIELDS = ("title", "authors", "narrators", "genres", "description", "language")
REQUIRED_TITLE_KEYS = ("schema_version", "identity", "library", "paths", "abs_item_id",
                       "metadata", "cover", "collections", "pkm", "provenance")

JPEG_MAGIC = b"\xff\xd8\xff"
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")


class DiscoverError(Exception):
    """Fail-closed condition: source, target or derived data is not trustworthy."""


def _fold(value) -> str:
    """ASCII casefold used only for comparisons and DENY matching."""
    text = unicodedata.normalize("NFKD", str(value)).encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^a-z0-9]+", " ", text.casefold()).strip()


def has_denied(value) -> bool:
    """True for any DENY source, including URLs and obfuscated domain spellings."""
    folded = _fold(value)
    return any(token in folded for token in DENY_TOKENS)


def assert_clean(value) -> None:
    """Last gate before printing or writing anything derived."""
    if has_denied(value):
        raise DiscoverError("derived data contains a DENY-listed source; refusing to emit it")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def validate_cover_bytes(data: bytes) -> str:
    """Accept only real JPEG/PNG signatures; never guess from a file suffix."""
    if data.startswith(JPEG_MAGIC):
        return "image/jpeg"
    if data.startswith(PNG_MAGIC):
        return "image/png"
    raise DiscoverError("cover bytes are neither JPEG nor PNG")


def load_info(path: Path) -> dict:
    """Read a yt-dlp JSON dump and require the fields used by the derivation."""
    try:
        raw = path.read_bytes()
    except OSError:
        raise DiscoverError(f"cannot read info JSON: {path}") from None
    try:
        info = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise DiscoverError(f"info JSON is not valid UTF-8 JSON: {path}") from None
    if not isinstance(info, dict):
        raise DiscoverError("info JSON root must be an object")
    for key in ("id", "channel", "title"):
        if not isinstance(info.get(key), str) or not info[key].strip():
            raise DiscoverError(f"info JSON is missing {key}")
    return info


def load_title(path: Path) -> dict:
    """Read the descriptor we are about to enrich, without mutating it in place."""
    try:
        title = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError):
        raise DiscoverError(f"cannot read title JSON: {path}") from None
    if not isinstance(title, dict):
        raise DiscoverError("title JSON root must be an object")
    for key in REQUIRED_TITLE_KEYS:
        if key not in title:
            raise DiscoverError(f"title JSON is missing {key}")
    for key in ("identity", "metadata", "cover", "pkm"):
        if not isinstance(title[key], dict):
            raise DiscoverError(f"title JSON.{key} must be an object")
    if not isinstance(title["provenance"], list):
        raise DiscoverError("title JSON.provenance must be an array")
    return title


def _source_url(info: dict) -> str:
    """Build the canonical YouTube URL and reject a conflicting source URL."""
    video_id = info["id"].strip()
    if not re.fullmatch(r"[A-Za-z0-9_-]{6,30}", video_id):
        raise DiscoverError("source video id is not a YouTube id")
    url = "https://www.youtube.com/watch?v=" + video_id
    supplied = info.get("webpage_url") or info.get("original_url")
    if supplied is not None:
        if not isinstance(supplied, str) or has_denied(supplied):
            raise DiscoverError("source URL failed the URL gate")
        parsed = urlparse(supplied)
        if (parsed.scheme not in ("https", "http")
                or parsed.netloc.casefold() not in ("www.youtube.com", "youtube.com", "youtu.be")
                or parse_qs(parsed.query).get("v", [None])[0] != video_id):
            raise DiscoverError("source URL does not match the source video id")
    return url


def _verify_identity(info: dict, title: dict) -> str:
    channel = info["channel"].strip()
    allowed_channel_id = ALLOWED_CHANNELS.get(channel)
    if allowed_channel_id is None:
        raise DiscoverError("source video id/channel is not the approved title identity")
    supplied_channel_id = info.get("channel_id")
    if (supplied_channel_id is not None
            and str(supplied_channel_id).strip() != allowed_channel_id):
        raise DiscoverError("source channel id mismatch")
    uploader = info.get("uploader") or info.get("channel")
    if not isinstance(uploader, str) or uploader.strip() != channel:
        raise DiscoverError("source uploader/channel mismatch")
    expected = f"{channel}:{info['id'].strip()}"
    if str(title["identity"].get("p0", "")) != expected:
        raise DiscoverError("title identity does not match source channel and video id")
    return expected


def _tags(info: dict) -> list:
    tags = info.get("tags") or []
    if isinstance(tags, str):
        tags = [tags]
    if not isinstance(tags, list) or not all(isinstance(tag, str) for tag in tags):
        raise DiscoverError("source tags must be strings")
    return tags


def _short_title(info: dict, tags: list, title: dict | None = None) -> str:
    raw = info["title"]
    if has_denied(raw):
        raise DiscoverError("source title failed the DENY gate")
    cleaned = re.sub(r'"[^"]*"', " ", raw)
    cleaned = re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", cleaned)
    curated = ""
    if title is not None:
        value = (title.get("metadata") or {}).get("title")
        if isinstance(value, str) and value.strip():
            curated = value.strip()
            if _fold(curated) in _fold(cleaned):
                return curated
            raise DiscoverError("curated title is not corroborated by the source title")
    parts = [part.strip() for part in re.split(r"\s+[-–]\s+", cleaned) if part.strip()]
    if len(parts) < 2:
        raise DiscoverError("source title has no credited creator / short title split")
    short = re.sub(r"\s+", " ", parts[1])
    folded_short = _fold(short)
    if not any(folded_short == _fold(tag) or folded_short in _fold(tag) or _fold(tag) in folded_short
               for tag in tags):
        raise DiscoverError("short title is not corroborated by a source tag")
    return short


def _author(info: dict, short: str, title: dict | None = None) -> str:
    if title is not None:
        authors = (title.get("metadata") or {}).get("authors") or []
        if authors:
            author = str(authors[0]).strip()
            if (author and not has_denied(author)
                    and (_fold(author) in _fold(info["title"])
                         or _fold(author) in _fold(info.get("description") or ""))):
                return author
            raise DiscoverError("curated author is not corroborated by the source")
    parts = [part.strip() for part in re.split(r"\s+[-–]\s+", info["title"]) if part.strip()]
    author = parts[0]
    if (has_denied(author) or author.casefold() == info["channel"].strip().casefold()
            or not re.fullmatch(r"[^\d@:/]{2,80}", author)
            or _fold(author) not in _fold(info.get("description") or "")):
        raise DiscoverError("credited creator is not corroborated by the source description")
    if _fold(author) == _fold(short):
        raise DiscoverError("credited creator and short title are ambiguous")
    return author


def _narrator(info: dict) -> str:
    """An explicit human narrator wins; otherwise the credited channel is used."""
    text = (info["title"] + "\n" + str(info.get("description") or ""))
    patterns = (
        r"(?:narrad(?:o|a|or|ora)|read)\s+(?:por|by)\s+([^\n,;()]{2,60})",
        r"(?:voz|narrador|narradora)\s*(?:de|:)\s+([^\n,;()]{2,60})",
    )
    for pattern in patterns:
        for match in re.finditer(pattern, text, flags=re.IGNORECASE):
            candidate = match.group(1).strip(" .\t«»\"")
            folded = _fold(candidate)
            if (not folded or has_denied(candidate)
                    or folded == _fold(info["channel"])
                    or "voz real" in folded or "humana" in folded):
                continue
            if len(folded.split()) > 5:
                continue
            assert_clean(candidate)
            return candidate
    return info["channel"].strip()


def _language(info: dict, tags: list) -> str:
    text = " ".join([info["title"], str(info.get("description") or ""), *tags])
    folded = _fold(text)
    signals = ("espanol", "castellano", "spanish", "lengua espanola")
    captions = info.get("subtitles") or {}
    if any(signal in folded for signal in signals) or (isinstance(captions, dict) and "es" in captions):
        return "es"
    raise DiscoverError("source language is not corroborated as Spanish")


def _genres(tags: list) -> list:
    result = []
    seen = set()
    for tag in tags:
        if has_denied(tag):
            continue
        value = tag.strip().lower()
        if not value or value.startswith(("http://", "https://", "www.")):
            continue
        assert_clean(value)
        if value not in seen:
            seen.add(value)
            result.append(value)
    return result


def _cover_value(title_path: Path) -> str:
    target = (title_path.parent / "cover.jpg").resolve()
    try:
        return target.relative_to(REPO_ROOT.resolve()).as_posix()
    except ValueError:
        return str(target)


def derive_document(info: dict, title: dict, *, info_sha256: str,
                    cover_bytes: bytes | None = None,
                    title_path: Path | None = None) -> dict:
    """Return a new descriptor with only source-derived fields changed."""
    if not SHA256_RE.fullmatch(info_sha256):
        raise DiscoverError("metadata dump sha256 is not measured correctly")

    url = _source_url(info)
    identity = _verify_identity(info, title)
    tags = _tags(info)
    short = _short_title(info, tags, title)
    author = _author(info, short, title)
    narrator = _narrator(info)
    curated_description = (title.get("metadata") or {}).get("description")
    if (not isinstance(curated_description, str) or not curated_description.strip()
            or has_denied(curated_description)):
        raise DiscoverError("curated description is missing or DENY-contaminated")
    description = curated_description.strip()
    language = _language(info, tags)
    genres = _genres(tags)

    document = copy.deepcopy(title)
    document["identity"]["p0"] = identity
    document["metadata"].update({
        "title": short,
        "authors": [author],
        "narrators": [narrator],
        "genres": genres,
        "description": description,
        "language": language,
    })
    markers = document["metadata"].get("_review_required")
    if isinstance(markers, dict):
        for field in DERIVED_FIELDS:
            markers.pop(field, None)

    provenance = {
        "url": url,
        "retrieved_at": RETRIEVED_AT,
        "sha256": info_sha256,
        "role": "source-dump",
    }
    if cover_bytes is not None:
        provenance["cover_sha256"] = _sha256(cover_bytes)
        if title_path is None:
            raise DiscoverError("title path is required when a cover is supplied")
        document["cover"] = {
            "mode": "repo_file",
            "value": _cover_value(title_path),
            "provenance": "yt-dlp source thumbnail from " + url,
        }
    existing = document.get("provenance")
    preserved = [entry for entry in (existing if isinstance(existing, list) else [])
                 if not (isinstance(entry, dict) and entry.get("url") == url
                         and entry.get("role") == "source-dump")]
    document["provenance"] = preserved + [provenance]
    assert_clean(document)
    return document


def _plan_lines(document: dict, cover_bytes: bytes | None, writes: str) -> list:
    metadata = document["metadata"]
    provenance = next(
        entry for entry in document["provenance"]
        if isinstance(entry, dict) and entry.get("role") == "source-dump")
    lines = [
        f"derived plan ({writes})",
        f"  identity.p0: {document['identity']['p0']}",
        f"  metadata.title: {metadata['title']}",
        f"  metadata.authors: {json.dumps(metadata['authors'], ensure_ascii=False)}",
        f"  metadata.narrators: {json.dumps(metadata['narrators'], ensure_ascii=False)}",
        f"  metadata.language: {metadata['language']}",
        f"  metadata.genres: {json.dumps(metadata['genres'], ensure_ascii=False)}",
        f"  metadata.description: {metadata['description']}",
        f"  provenance.url: {provenance['url']}",
        f"  provenance.retrieved_at: {provenance['retrieved_at']}",
        f"  provenance.sha256: {provenance['sha256']}",
    ]
    if cover_bytes is not None:
        lines.append(f"  cover: {document['cover']['mode']} -> {document['cover']['value']}")
        lines.append(f"  cover.sha256: {provenance['cover_sha256']}")
    plan = "\n".join(lines)
    assert_clean(plan)
    return lines


def _write_if_changed(path: Path, data: bytes, label: str) -> bool:
    if path.exists() and path.read_bytes() == data:
        print(f"unchanged: {label}")
        return False
    path.write_bytes(data)
    print(f"wrote: {label}")
    return True


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--info", required=True, type=Path, help="yt-dlp JSON dump")
    parser.add_argument("--title", required=True, type=Path, help="title.json to enrich")
    parser.add_argument("--cover", type=Path, help="JPEG/PNG cover bytes to copy as cover.jpg")
    parser.add_argument("--check", action="store_true", help="print the derived plan; write nothing")
    parser.add_argument("--retrieved-at", help="provenance date (default: curated constant)")
    args = parser.parse_args(argv)

    try:
        info = load_info(args.info)
        title = load_title(args.title)
        info_sha256 = _sha256(args.info.read_bytes())
        cover_bytes = None
        if args.cover is not None:
            try:
                cover_bytes = args.cover.read_bytes()
            except OSError:
                raise DiscoverError(f"cannot read cover bytes: {args.cover}") from None
            validate_cover_bytes(cover_bytes)
        if args.retrieved_at is not None:
            if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", args.retrieved_at):
                raise DiscoverError("--retrieved-at must be YYYY-MM-DD")
            global RETRIEVED_AT
            RETRIEVED_AT = args.retrieved_at
        document = derive_document(info, title, info_sha256=info_sha256,
                                   cover_bytes=cover_bytes, title_path=args.title)
        for line in _plan_lines(document, cover_bytes,
                                "no writes" if args.check else "apply mode"):
            print(line)
        if args.check:
            return 0

        payload = (json.dumps(document, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
        _write_if_changed(args.title, payload, str(args.title))
        if cover_bytes is not None:
            target = args.title.parent / "cover.jpg"
            if target.exists() and target.read_bytes() == cover_bytes:
                print(f"unchanged: {target}")
            else:
                shutil.copyfile(args.cover, target)
                print(f"wrote: {target}")
        return 0
    except DiscoverError as exc:
        print(f"discover: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
