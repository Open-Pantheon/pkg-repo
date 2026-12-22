#!/usr/bin/env bash
# Creates the repository's keys. Run it once, on your own computer, never on a
# server or in CI.
#
#   create-key.sh <new-folder>
#
# It leaves these files in <new-folder>:
#   open-pantheon.asc        public key; goes into this repository and Hermes' installer
#   ci-signing-subkey.asc    secret; goes into the GitHub secret, then delete it
#   primary-key.backup.gpg   secret, encrypted with a passphrase it asks for; keep offline
#   revocation.asc           announces that the key must no longer be trusted; keep offline
#
# The primary key only certifies. If the subkey leaks, revoke it and make a new
# one with the primary key. The keys do not expire: installed systems only get a
# new copy of the public key when the user runs the installer again.
set -euo pipefail

out=${1:?usage: create-key.sh <new-folder>}
name=${KEY_NAME:-Open Pantheon packages}
umask 077
[ ! -e "$out" ] || { echo "$out already exists; choose a new folder" >&2; exit 1; }

if [ -n "${BACKUP_PASSPHRASE_FILE:-}" ]; then
  passphrase=$(cat "$BACKUP_PASSPHRASE_FILE")
else
  echo "Choose a passphrase for the backup of the primary key. Without it the backup is useless."
  while true; do
    IFS= read -r -s -p "Passphrase (12 characters or more): " passphrase < /dev/tty; echo
    [ "${#passphrase}" -ge 12 ] || { echo "Too short."; continue; }
    IFS= read -r -s -p "Again: " again < /dev/tty; echo
    [ "$passphrase" != "$again" ] || break
    echo "They differ."
  done
fi

mkdir "$out"
out=$(realpath "$out")
finished=0

GNUPGHOME=$(mktemp -d /dev/shm/pkg-repo-key.XXXXXX)
export GNUPGHOME
# Half a set of keys is of no use: the primary key only exists in memory until
# its backup is written.
trap 'gpgconf --kill gpg-agent 2>/dev/null || true; rm -rf -- "$GNUPGHOME"; [ "$finished" = 1 ] || rm -rf -- "$out"' EXIT

gpg --batch --quiet --passphrase '' --quick-generate-key "$name" ed25519 cert never
primary=$(gpg --batch --list-keys --with-colons | awk -F: '$1 == "fpr" && !found++ { print $10 }')
gpg --batch --quiet --passphrase '' --quick-add-key "$primary" ed25519 sign never
subkey=$(gpg --batch --list-keys --with-colons | awk -F: '$1 == "fpr" { last = $10 } END { print last }')

gpg --batch --armor --output "$out/open-pantheon.asc" --export "$primary"
chmod 644 "$out/open-pantheon.asc"
gpg --batch --armor --output "$out/ci-signing-subkey.asc" --export-secret-subkeys "$subkey!"
sed 's/^:---/---/' "$GNUPGHOME/openpgp-revocs.d/$primary.rev" > "$out/revocation.asc"

gpg --batch --armor --output "$GNUPGHOME/primary.asc" --export-secret-keys "$primary"
gpg --batch --pinentry-mode loopback --passphrase-fd 3 --symmetric --cipher-algo AES256 \
  --output "$out/primary-key.backup.gpg" "$GNUPGHOME/primary.asc" 3< <(printf '%s\n' "$passphrase")

# A backup nobody can open is worse than none.
gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 --decrypt "$out/primary-key.backup.gpg" \
  3< <(printf '%s\n' "$passphrase") 2> /dev/null | cmp --silent - "$GNUPGHOME/primary.asc"
finished=1

echo "Primary key: $primary"
echo "Signing subkey: $subkey"
echo "Files are in $out"
