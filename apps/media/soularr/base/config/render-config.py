#!/usr/bin/env python3
"""Render soularr's config.ini from a template + environment (S3).

Why a renderer instead of a plain ConfigMap mount: the file must carry two API
keys (slskd's, and Lidarr's once L3b lands), and a ConfigMap cannot hold
secrets. Why not an ExternalSecret holding the whole file: the non-secret
shape would leave git, and an unreviewable config file is worse than the 20
lines of code below.

Contract:
  * every ``__NAME__`` token in the template is replaced by ``$NAME``;
  * a token whose variable is UNSET renders as an empty string and is
    reported on stderr (the Lidarr key is legitimately absent until L3b —
    a hard failure there would make the pod unstartable for no reason);
  * comment lines (leading ``#`` or ``;``) are passed through untouched, so
    prose about tokens is never substituted;
  * the output is written atomically (tmp + rename) with mode 0640;
  * exit code is non-zero only for I/O problems, so a bad template fails the
    init container instead of starting soularr against a half-written file.

Usage: render-config.py <template> <output>
"""

import os
import re
import sys
import tempfile

# __SLSKD_API_KEY__ -> SLSKD_API_KEY. Deliberately narrow (upper snake only)
# so nothing else in the template can be mangled by accident.
TOKEN = re.compile(r"__([A-Z][A-Z0-9_]*)__")


def render(template_text, environ):
    missing = []

    def substitute(match):
        name = match.group(1)
        value = environ.get(name)
        if value is None:
            missing.append(name)
            return ""
        # Newlines would break the INI line structure; a trailing newline in
        # an env value is the realistic case (echo without -n).
        return value.strip("\r\n")

    # Comment lines are passed through untouched. Measured 2026-11-13: the
    # template's own prose mentioned a `__NAME__`-shaped token, the regex below
    # happily substituted it, and the renderer logged a confusing
    # "NAME is unset" for a line that was only a comment. Prose about tokens is
    # not a token, and a template should not need to police its own comments.
    rendered_lines = []
    for line in template_text.splitlines(keepends=True):
        stripped = line.lstrip()
        if stripped.startswith(("#", ";")):
            rendered_lines.append(line)
        else:
            rendered_lines.append(TOKEN.sub(substitute, line))

    return "".join(rendered_lines), missing


def main(argv):
    if len(argv) != 3:
        sys.stderr.write("usage: render-config.py <template> <output>\n")
        return 2

    template_path, output_path = argv[1], argv[2]
    with open(template_path, "r", encoding="utf-8") as handle:
        rendered, missing = render(handle.read(), os.environ)

    for name in missing:
        sys.stderr.write(f"render-config: {name} is unset, rendered as empty\n")

    directory = os.path.dirname(os.path.abspath(output_path)) or "."
    handle = tempfile.NamedTemporaryFile(
        "w", encoding="utf-8", dir=directory, prefix=".config.ini.", delete=False
    )
    try:
        handle.write(rendered)
        handle.flush()
        os.fsync(handle.fileno())
        handle.close()
        os.chmod(handle.name, 0o640)
        os.replace(handle.name, output_path)
    except BaseException:
        handle.close()
        if os.path.exists(handle.name):
            os.unlink(handle.name)
        raise

    sys.stderr.write(f"render-config: wrote {output_path} ({len(rendered)} bytes)\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
