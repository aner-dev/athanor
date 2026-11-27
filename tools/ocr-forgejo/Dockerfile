# Job image for OpenCodeReview on Forgejo Actions (athanor vendor).
#
# Provenance: Evobug ocr-forgejo (https://git.evobug.com/Evobug/ocr-forgejo),
# itself glue over alibaba/open-code-review. See tools/ocr-forgejo/VENDOR.md.
#
# Why a custom image rather than the stock `docker` label (node:22-bookworm):
#   - ocr requires git >= 2.41; bookworm ships 2.39.5. Alpine 3.x ships 2.49.
#   - baking the pinned ocr binary + the posting glue in means each job does no
#     install work and no network fetch beyond the LLM API and Forgejo itself.
#
# Build/push is a manual ceremony (podman build --format oci, internal CA in
# the trust store, push to registry.athanor.local, digest re-pin in the
# runner labels). No CI build job on purpose — see VENDOR.md.

FROM oven/bun:1-alpine

# The OpenCodeReview release baked into this image. Bump together with the image
# tag so a running label always names an exact reviewer version.
# Pinned to the version the pilot bake-off validates (v1.8.8 -> v1.14.4).
ARG OCR_VERSION=v1.14.4

# nodejs — Forgejo Actions executes JavaScript actions (actions/checkout) using
#          the job container's own node. Without it, checkout fails.
# git    — ocr needs >= 2.41 for its diff / merge-base handling.
# bash, tar, curl, ca-certificates — assumed present by common actions.
RUN apk add --no-cache nodejs git ca-certificates curl bash tar

# Install ocr from the upstream release, verifying the published checksum. This
# mirrors upstream's install.sh but pins the version instead of resolving
# "latest" at build time, so an image tag is reproducible.
RUN set -eux; \
    arch="$(uname -m)"; \
    case "$arch" in \
      x86_64)  asset="opencodereview-linux-amd64" ;; \
      aarch64) asset="opencodereview-linux-arm64" ;; \
      *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
    esac; \
    base="https://github.com/alibaba/open-code-review/releases/download/${OCR_VERSION}"; \
    curl -fsSL -o /tmp/ocr "${base}/${asset}"; \
    curl -fsSL -o /tmp/sha256sum.txt "${base}/sha256sum.txt"; \
    want="$(awk -v a="$asset" '$2 == a {print tolower($1)}' /tmp/sha256sum.txt)"; \
    [ -n "$want" ] || { echo "no checksum entry for $asset" >&2; exit 1; }; \
    got="$(sha256sum /tmp/ocr | awk '{print tolower($1)}')"; \
    [ "$got" = "$want" ] || { echo "checksum mismatch: got $got want $want" >&2; exit 1; }; \
    install -m 0755 /tmp/ocr /usr/local/bin/ocr; \
    rm -f /tmp/ocr /tmp/sha256sum.txt; \
    ocr --version

# The Forgejo glue: a tested library + two entrypoints.
COPY post-review.ts run-review.ts /usr/local/lib/ocr-forgejo/

RUN set -eux; \
    printf '#!/bin/sh\nexec bun /usr/local/lib/ocr-forgejo/run-review.ts "$@"\n' \
      > /usr/local/bin/ocr-forgejo-review; \
    printf '#!/bin/sh\nexec bun /usr/local/lib/ocr-forgejo/post-review.ts "$@"\n' \
      > /usr/local/bin/ocr-post-review; \
    chmod 0755 /usr/local/bin/ocr-forgejo-review /usr/local/bin/ocr-post-review

# The bun base image sets an entrypoint and a non-root user; Forgejo Actions
# drives the container with its own shell and expects to own the workspace.
ENTRYPOINT []
CMD ["sh"]
USER root
