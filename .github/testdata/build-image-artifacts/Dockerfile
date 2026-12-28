# Test image of build-image.yml's `artifacts` (ci.yml): the test binary
# release-rust.yml built in the same run and its extra file, one of each per
# architecture, on `scratch`.
# `TARGETARCH`, which BuildKit sets in the global scope, picks the stage.
FROM scratch AS bin-amd64
COPY --chmod=0555 bin-x86_64-unknown-linux-musl/release-test /release-test
COPY --chmod=0444 bin-x86_64-unknown-linux-musl/release-test.txt /release-test.txt

FROM scratch AS bin-arm64
COPY --chmod=0555 bin-aarch64-unknown-linux-musl/release-test /release-test
COPY --chmod=0444 bin-aarch64-unknown-linux-musl/release-test.txt /release-test.txt

FROM bin-${TARGETARCH}
USER 65534
HEALTHCHECK NONE
ENTRYPOINT ["/release-test"]
