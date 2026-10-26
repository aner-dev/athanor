# Build stage: pinned Zola release image (Zola publishes no `latest`).
FROM ghcr.io/getzola/zola:v0.23.6@sha256:722c7af3c6a7c0ccc37f01d85d47ee3e8b53ea6399f2b7dd7f9b82af7624fd61 AS build
COPY . /project
WORKDIR /project
# NOTE: upstream image is scratch-based; the binary is /zola (ENTRYPOINT),
# not on PATH — invoke by absolute path.
RUN ["/zola", "build"]

# Runtime stage: static file server, digest-pinned.
FROM ghcr.io/static-web-server/static-web-server:2@sha256:94618e3d17802265a21926217e6f9e7832b311b6fbf5933684001739fafed06a
COPY --from=build /project/public /public
EXPOSE 80
