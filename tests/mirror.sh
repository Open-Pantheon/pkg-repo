#!/usr/bin/env bash
# Checks the mirror script against a local server: a first copy, an update, and
# three ways an intruder could change what it copies. Needs python3, gpg, gpgv.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
work=$(mktemp -d)
server=''
cleanup() {
  [ -z "$server" ] || kill "$server" 2> /dev/null || true
  GNUPGHOME=$work/gpg gpgconf --kill gpg-agent 2> /dev/null || true
  rm -rf -- "$work"
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

export GNUPGHOME=$work/gpg
mkdir -m 700 "$GNUPGHOME"
for who in project intruder; do
  gpg --batch --quiet --passphrase '' --quick-generate-key "$who" ed25519 sign never 2> /dev/null
done
gpg --batch --export project > "$work/project.gpg"

publish() {
  (cd "$work/site" && find . -type f ! -name 'MANIFEST*' -printf '%P\0' | sort -z | xargs -0 sha256sum > MANIFEST)
  gpg --batch --yes --local-user "$1" --armor --detach-sign --output "$work/site/MANIFEST.asc" "$work/site/MANIFEST"
}
mkdir -p "$work/site/deb" "$work/root"
echo one > "$work/site/deb/hermes_1+r2.deb"
echo same > "$work/site/keep"
publish project

python3 -m http.server 0 --bind 127.0.0.1 --directory "$work/site" > "$work/http.log" 2>&1 &
server=$!
for _ in $(seq 50); do
  port=$(ss -ltnpH 2> /dev/null | awk -v p="pid=$server," 'index($0, p) && !found++ { sub(/.*:/, "", $4); print $4 }')
  [ -z "$port" ] || break
  sleep 0.1
done
copy() { MIRROR_SOURCE=http://127.0.0.1:$port MIRROR_ROOT=$work/root MIRROR_KEY=$work/project.gpg bash "$here/../mirror/pkg-repo-mirror" > "$work/log" 2>&1; }
served() { cat "$work/root/current/deb/"*; }

copy || { cat "$work/log"; fail "first copy"; }
[ "$(served)" = one ] || fail "wrong content after the first copy"
first=$(readlink "$work/root/current")
copy || fail "a copy with nothing new"
[ "$(readlink "$work/root/current")" = "$first" ] || fail "switched versions with nothing new"
echo "ok: first copy, and nothing to do"

rm "$work/site/deb/"*; echo two > "$work/site/deb/hermes_1+r3.deb"; publish project
copy || { cat "$work/log"; fail "update"; }
[ "$(served)" = two ] || fail "wrong content after the update"
[ "$work/root/current/keep" -ef "$work/root/$first/keep" ] || fail "an unchanged file was copied again"
[ -e "$work/root/$first/deb/hermes_1+r2.deb" ] || fail "the previous version is gone too early"
echo "ok: update in one step, previous version kept"

good=$(readlink "$work/root/current")
refused() {
  if copy; then fail "accepted $1"; fi
  [ "$(readlink "$work/root/current")" = "$good" ] && [ "$(served)" = two ] || fail "$1 reached readers"
  [ ! -e "$work/root/.incoming" ] || fail "left files behind after $1"
  echo "ok: refused $1"
}
echo evil > "$work/site/deb/hermes_1+r3.deb"; echo three > "$work/site/keep"
(cd "$work/site" && sha256sum deb/hermes_1+r3.deb keep > MANIFEST)
refused "a list without a new signature"
publish intruder
refused "a list signed with another key"
publish project; echo worse > "$work/site/deb/hermes_1+r3.deb"
refused "a file that is not the signed one"
printf '%s  ../../escape\n' "$(echo x | sha256sum | cut -d' ' -f1)" > "$work/site/MANIFEST"
gpg --batch --yes --local-user project --armor --detach-sign --output "$work/site/MANIFEST.asc" "$work/site/MANIFEST"
refused "a path outside the folder"

for n in 4 5 6; do echo $n > "$work/site/deb/hermes_1+r3.deb"; publish project; copy || fail "version $n"; done
[ "$(ls "$work/root/versions" | wc -l)" = 2 ] || fail "old versions pile up"
echo "ok: old versions are removed"
