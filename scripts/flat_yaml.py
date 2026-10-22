#!/usr/bin/env python3
"""Reader for the flat YAML subset used by the observability contract files.

python3 STDLIB ONLY, deliberately: no pyyaml and no yq. The CI image's system
python3 is not guaranteed to carry pyyaml, and `yq eval-all` cross-products
apiVersion/kind across documents (the failure mode
scripts/check-schema-coverage.sh exists to avoid).

The subset (enforced, not assumed):

  - a top-level mapping of scalar keys, plus at most one list-of-mappings key;
  - every list item is a mapping written as `- key: value` followed by
    `  key: value` continuation lines;
  - every value is a scalar on the same line;
  - a value that contains a colon is double-quoted;
  - comments start a line (`#`) and are ignored; no inline comments.

Anything outside the subset raises FlatYamlError with a file:line prefix.
"""

import os


class FlatYamlError(Exception):
    """A violation of the flat YAML subset."""


def _unquote(value):
    value = value.strip()
    if len(value) >= 2 and value[0] == '"' and value[-1] == '"':
        return value[1:-1].replace('\\"', '"')
    if len(value) >= 2 and value[0] == "'" and value[-1] == "'":
        return value[1:-1]
    return value


def load(path, list_key=None, item_keys=None):
    """Parse a flat YAML file.

    Returns a dict: scalar top-level keys plus, when `list_key` is given, the
    value `list_key` as a list of dicts.
    """
    if not os.path.isfile(path):
        raise FlatYamlError("%s: file not found" % path)

    result = {}
    items = []
    current = None
    in_list = False

    with open(path, "r", encoding="utf-8") as handle:
        for lineno, raw in enumerate(handle, 1):
            line = raw.rstrip("\n")
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue

            if stripped.startswith("- "):
                if list_key is None:
                    raise FlatYamlError("%s:%d: list item outside a list key" % (path, lineno))
                if current is not None:
                    items.append(current)
                current = {}
                body = stripped[2:]
                if ":" not in body:
                    raise FlatYamlError("%s:%d: list item must start with 'key: value'" % (path, lineno))
                key, _, value = body.partition(":")
                key = key.strip()
                if item_keys is not None and key not in item_keys:
                    raise FlatYamlError("%s:%d: unknown key %r (allowed: %s)" % (path, lineno, key, ", ".join(item_keys)))
                current[key] = _unquote(value)
                continue

            if ":" not in stripped:
                raise FlatYamlError("%s:%d: expected 'key: value', got %r" % (path, lineno, stripped))

            key, _, value = stripped.partition(":")
            key = key.strip()
            value = _unquote(value)

            if not line.startswith(" "):
                # top-level key
                if current is not None:
                    items.append(current)
                    current = None
                if value == "":
                    if list_key is not None and key == list_key:
                        in_list = True
                    else:
                        raise FlatYamlError("%s:%d: key %r has no value and is not the list key" % (path, lineno, key))
                    continue
                if key in result:
                    raise FlatYamlError("%s:%d: duplicate key %r" % (path, lineno, key))
                result[key] = value
                continue

            if not in_list:
                raise FlatYamlError("%s:%d: indented key %r outside a list" % (path, lineno, key))
            if current is None:
                raise FlatYamlError("%s:%d: continuation line before any list item" % (path, lineno))
            if item_keys is not None and key not in item_keys:
                raise FlatYamlError("%s:%d: unknown key %r (allowed: %s)" % (path, lineno, key, ", ".join(item_keys)))
            if key in current:
                raise FlatYamlError("%s:%d: duplicate key %r" % (path, lineno, key))
            current[key] = value

    if current is not None:
        items.append(current)

    if list_key is not None:
        result[list_key] = items
    return result
