# GreptimeDB cache pilot

The release comparison isolates the Ubuntu AMD64 nightly-profile binary build.
Both arms use the public dev-builder manifest used in the upstream beta job and
run the same `make build` target, Cargo profile and features. The BoringCache
arm adds BuildKit cache mounts for Cargo's registry, Git store and target
directory. BuildKit exports the binary after copying it out of the target mount.

The seed is `v1.4.0-nightly-20261208` and the changed-source test uses
`v1.4.0-beta.1`. The cold phase can publish. Replay and changed-source runs
restore from that seed and use fresh machines. The upstream control uses a
fresh machine and its original `make build-by-dev-builder` command each time.
Use the same AMD64 `c6i.4xlarge`, Ubuntu AMI `ami-0d97d7f07b25dd693` and
500 GiB root disk in both arms. This comparison covers one binary build and
omits integration tests, other artifacts and release publication.

Configure an AWS remote named `release` in the repo cache plan using an approved
BoringCache AWS compute connection. Use `upstream-release.sh` on a fresh worker
for the control. Run `docker-release.sh` from the caller with the phase, clean
source checkout and fresh output directory. Preserve both logs and all result
records. Report EC2 setup and command duration separately.

The manual Clippy workflow keeps the upstream toolchain setup and
`make clippy` command on GitHub-hosted runners. The GitHub arm uses
`Swatinem/rust-cache` and the BoringCache arm uses an archive profile. Cold runs
seed each backend from main. Replay and changed-source runs restore without
writing. Complete the BoringCache workspace connection through the `enroll`
dispatch before running that arm.
