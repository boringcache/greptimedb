#!/usr/bin/env bash
set -euo pipefail

phase=${1:?Specify cold, replay or changed}
seed=ef0b90c6f8de3682e0b1ad84b4151ea0afaf1559
changed=4398648f0af2ce3cc2960014c860d06266adc942
case "$phase" in
  cold|replay) source_commit=$seed ;;
  changed) source_commit=$changed ;;
  *) exit 64 ;;
esac
evidence="pilot-evidence-upstream-$phase"
mkdir -p "$evidence"
builder_tag=1.98.1-7f0f592b-20261008091949
builder_digest=sha256:7e5ea16c9fd3223cf3a11db6ccf73d337efe97b0af966a0904f39455297e9860

if ! command -v docker >/dev/null || ! command -v make >/dev/null; then
  # shellcheck source=/dev/null
  . /etc/os-release
  export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l
  apt-get -o DPkg::Lock::Timeout=120 update -qq
  apt-get -o DPkg::Lock::Timeout=120 install -y --no-install-recommends curl ca-certificates file make
  install -d -m 0755 /etc/apt/keyrings
  curl -fsSL --retry 3 https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod 0644 /etc/apt/keyrings/docker.asc
  printf 'deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' "$VERSION_CODENAME" > /etc/apt/sources.list.d/docker.list
  apt-get -o DPkg::Lock::Timeout=120 update -qq
  apt-get -o DPkg::Lock::Timeout=120 install -y --no-install-recommends docker-ce docker-ce-cli containerd.io docker-buildx-plugin
fi
if ! docker info >/dev/null 2>&1; then
  daemon_log=$(mktemp)
  dockerd --exec-opt native.cgroupdriver=cgroupfs > "$daemon_log" 2>&1 &
  docker_pid=$!
  trap 'kill "$docker_pid" 2>/dev/null || true' EXIT
  for _ in {1..20}; do
    if docker info >/dev/null 2>&1; then break; fi
    kill -0 "$docker_pid" 2>/dev/null || break
    sleep 1
  done
  if ! docker info >/dev/null 2>&1; then
    tail -100 "$daemon_log" >&2
    exit 1
  fi
fi
docker version --format '{{.Server.Version}}' > "$evidence/docker-version.txt"
docker buildx version >> "$evidence/docker-version.txt"

git init --quiet greptimedb
git -C greptimedb fetch --quiet --depth 1 --no-tags https://github.com/GreptimeTeam/greptimedb.git "$source_commit"
git -C greptimedb -c advice.detachedHead=false checkout --quiet --detach FETCH_HEAD
test "$(git -C greptimedb rev-parse HEAD)" = "$source_commit"
test -z "$(git -C greptimedb status --porcelain)"
printf '%s\n' "$source_commit" > "$evidence/source.txt"
{
  uname -a
  lscpu
  lsblk -o NAME,SIZE,TYPE
  df -h .
} > "$evidence/worker.txt"

start=$SECONDS
build_status=0
(
  cd greptimedb
  make build-by-dev-builder CARGO_PROFILE=nightly FEATURES=servers/dashboard \
    BASE_IMAGE=ubuntu IMAGE_REGISTRY=public.ecr.aws/i8k6a5e1 IMAGE_NAMESPACE=greptime \
    DEV_BUILDER_IMAGE_TAG="$builder_tag@$builder_digest"
) || build_status=$?
binary=greptimedb/target/nightly/greptime
elapsed=$((SECONDS - start))
printf '{"arm":"%s","phase":"%s","source":"%s","seconds":%s,"build_exit":%s}\n' \
  upstream "$phase" "$source_commit" "$elapsed" "$build_status" | tee "$evidence/timing.json"
((build_status == 0)) || exit "$build_status"

file "$binary" | tee "$evidence/file.txt"
grep -q 'ELF 64-bit.*x86-64' "$evidence/file.txt"
sha256sum "$binary" | tee "$evidence/sha256.txt"
"$binary" --version | tee "$evidence/version.txt"
grep -Fx "commit: $source_commit" "$evidence/version.txt"
