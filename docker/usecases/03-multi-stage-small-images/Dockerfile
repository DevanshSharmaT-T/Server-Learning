# syntax=docker/dockerfile:1

# ============================================================================
# Stage 1: "build". Full Go toolchain (hundreds of MB). Nothing from this
# stage ships unless we explicitly COPY --from it below.
# ============================================================================
FROM golang:1.23-alpine AS build

WORKDIR /src

# Module file first, so it is cached separately from the code. This app has
# no dependencies; a real project would also copy go.sum and run
# `go mod download` here, so dependencies are only re-downloaded when
# go.mod/go.sum change.
COPY go.mod ./

COPY *.go ./

# CGO_ENABLED=0: a fully static binary that needs no C library at runtime.
#   Required for scratch, which has no libc at all.
# -trimpath: no local file paths baked into the binary.
# -ldflags="-s -w": strip debug symbols, a few MB smaller.
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/server .

# ============================================================================
# Stage 2: the final image. `scratch` is completely empty: no shell, no
# package manager, no libc, no /etc/passwd. Only what we copy in.
# ============================================================================
FROM scratch

COPY --from=build /out/server /server

# Non-root. scratch has no /etc/passwd, so a user name like "app" cannot be
# resolved; numeric UID:GID always works. 65532 is the conventional
# "nonroot" ID used by distroless images.
USER 65532:65532

EXPOSE 8080

# No curl or wget in scratch: the binary probes itself (see main.go).
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["/server", "-healthcheck"]

# ENTRYPOINT, exec form: /server is PID 1 and receives SIGTERM directly.
ENTRYPOINT ["/server"]
