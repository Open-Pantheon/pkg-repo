#!/usr/bin/env bash
# Builds the whole site: every channel, the public key and a signed list of
# every file, which mirrors check. Runs in the builder image, without network.
#
#   build-site.sh <downloads-dir> <sources.txt> <site-dir>  < signing-subkey.asc
set -euo pipefail

downloads=$1 sources=$2 site=$3
here=$(realpath "$(dirname "$0")")

# The secret key only ever exists in memory.
GNUPGHOME=$(mktemp -d /dev/shm/pkg-repo-signing.XXXXXX)
export GNUPGHOME
trap 'gpgconf --kill gpg-agent 2>/dev/null || true; rm -rf -- "$GNUPGHOME"' EXIT
gpg --batch --quiet --import
SIGNING_KEY=$(gpg --batch --list-secret-keys --with-colons | awk -F: '
  $1 == "sec" || $1 == "ssb" { usable = ($12 ~ /s/ && $15 != "#") }
  $1 == "fpr" && usable && !found++ { print $10 }')
[ -n "$SIGNING_KEY" ] || { echo "no usable signing key on stdin" >&2; exit 1; }
export SIGNING_KEY

rm -rf -- "$site"
mkdir -p "$site"
for channel in $(cut -d' ' -f1 "$sources" | sort -u); do
  "$here/build-repo.sh" "$downloads/$channel" "$site" "$channel"
done
cp "$here/open-pantheon.asc" "$site/"
cp "$sources" "$site/sources.txt"
cat > "$site/index.html" <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>Open Pantheon packages</title>
<p>Packages from <a href="https://github.com/Open-Pantheon">Open Pantheon</a> for Arch, Fedora, Ubuntu and Debian.
HTML

(
  cd "$site"
  find . -type f ! -name 'MANIFEST*' -printf '%P\0' | LC_ALL=C sort -z | xargs -0 sha256sum > MANIFEST
)
gpg --batch --yes --local-user "$SIGNING_KEY" --armor --detach-sign --output "$site/MANIFEST.asc" "$site/MANIFEST"
chmod -R u=rwX,go=rX "$site"

# Users have open-pantheon.asc. A signature it cannot check would lock them all out.
gpg --batch --yes --dearmor --output "$GNUPGHOME/public.gpg" "$here/open-pantheon.asc"
gpgv --quiet --keyring "$GNUPGHOME/public.gpg" "$site/MANIFEST.asc" "$site/MANIFEST"
echo "$(wc -l < "$site/MANIFEST") files, signed by $SIGNING_KEY"
