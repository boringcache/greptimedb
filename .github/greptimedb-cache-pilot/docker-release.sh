#!/usr/bin/env bash
set -euo pipefail

phase=${1:?Specify cold, replay or changed}
context=${2:?Path to a clean checkout of the pinned release source}
output=${3:?Path to a fresh result directory}
case "$phase" in
  cold|replay) source_commit=ef0b90c6f8de3682e0b1ad84b4151ea0afaf1559 ;;
  changed) source_commit=4398648f0af2ce3cc2960014c860d06266adc942 ;;
  *) exit 64 ;;
esac
test "$(git -C "$context" rev-parse HEAD)" = "$source_commit"
test -z "$(git -C "$context" status --porcelain)"
test ! -e "$output"
dockerfile=$(realpath "$(dirname "$0")/Dockerfile")
operation=--read-only
if [[ "$phase" == cold ]]; then operation=--write; fi

/usr/bin/time -p boringcache docker --verbose --remote release "$operation" -- \
  docker buildx build --file "$dockerfile" --platform linux/amd64 --progress plain \
    --build-arg "SOURCE_COMMIT=$source_commit" \
    --metadata-file "$output.metadata.json" --output "type=local,dest=$output" "$context"
file "$output/greptime" | tee "$output/file.txt"
grep -q 'ELF 64-bit.*x86-64' "$output/file.txt"
shasum -a 256 "$output/greptime" | tee "$output/sha256.txt"
strings "$output/greptime" | grep -F "$source_commit" > "$output/commit.txt"
