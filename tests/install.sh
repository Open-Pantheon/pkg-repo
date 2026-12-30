#!/usr/bin/env bash
# Installs Hermes from a built site in a container of every system it is for.
#
#   tests/install.sh <site-dir> [channel]
set -euo pipefail

site=$(realpath "$1") channel=${2:-stable}
here=$(realpath "$(dirname "$0")")
id=pkg-repo-test-$$
logs=$(mktemp -d)
cleanup() {
  docker rm --force "$id-web" > /dev/null 2>&1 || true
  docker network rm "$id" > /dev/null 2>&1 || true
  rm -rf -- "$logs"
}
trap cleanup EXIT

docker network create "$id" > /dev/null
docker run --detach --name "$id-web" --network "$id" --network-alias packages.test \
  --volume "$site:/usr/share/nginx/html:ro" nginx:alpine > /dev/null

declare -A tests
for image in archlinux:latest fedora:43 fedora:44 fedora:45 ubuntu:24.04 ubuntu:26.04; do
  docker run --rm --network "$id" --volume "$here/client.sh:/client.sh:ro" --volume "$here/../open-pantheon.asc:/open-pantheon.asc:ro" \
    "$image" bash /client.sh http://packages.test "$channel" > "$logs/$image" 2>&1 &
  tests[$image]=$!
done
failed=0
for image in "${!tests[@]}"; do
  if wait "${tests[$image]}"; then
    echo "ok   $image: $(tail -n 1 "$logs/$image")"
  else
    failed=1
    echo "FAIL $image"
    tail -n 25 "$logs/$image" | sed 's/^/     /'
  fi
done
exit "$failed"
