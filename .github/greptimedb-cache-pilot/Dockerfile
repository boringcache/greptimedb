FROM public.ecr.aws/i8k6a5e1/greptime/dev-builder-ubuntu:1.98.1-7f0f592b-20261008091949@sha256:7e5ea16c9fd3223cf3a11db6ccf73d337efe97b0af966a0904f39455297e9860 AS builder

WORKDIR /greptimedb
ARG SOURCE_COMMIT
ENV CARGO_TARGET_DIR=/out/target
RUN --mount=type=bind,target=/greptimedb,rw \
    --mount=type=cache,target=/root/.cargo/registry,sharing=locked \
    --mount=type=cache,target=/root/.cargo/git,sharing=locked \
    --mount=type=cache,target=/out/target,sharing=locked \
    test "$(git rev-parse HEAD)" = "$SOURCE_COMMIT" && \
    make build CARGO_PROFILE=nightly FEATURES=servers/dashboard && \
    install -Dm755 /out/target/nightly/greptime /release/greptime && \
    /release/greptime --version > /release/version.txt && \
    grep -Fx "commit: $SOURCE_COMMIT" /release/version.txt

FROM scratch
COPY --from=builder /release/ /
