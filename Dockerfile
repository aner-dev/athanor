# Stage 1: Extract the official runner binary
FROM code.forgejo.org/forgejo/runner:13.2.0 AS runner-bin

# Stage 2: Build a Podman-capable runner image
FROM fedora:latest

RUN dnf install -y podman fuse-overlayfs slirp4netns shadow-utils bash && dnf clean all

# Configure subuid/subgid for rootless Podman (UID 1000)
RUN echo "runner:100000:65536" > /etc/subuid && echo "runner:100000:65536" > /etc/subgid

COPY --from=runner-bin /bin/forgejo-runner /usr/local/bin/forgejo-runner
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

USER 1000:1000
ENTRYPOINT ["/entrypoint.sh"]
