#!/usr/bin/env bash
# Runs in a throwaway container: sets the repository up as Hermes' installer
# does, installs Hermes and asks for its version.
set -euo pipefail
url=$1 channel=$2
. /etc/os-release
export DEBIAN_FRONTEND=noninteractive

# The systems' own mirrors have slow moments.
retry() { "$@" || { sleep 15; "$@"; } || { sleep 45; "$@"; }; }

case "$ID" in
  arch)
    pacman-key --init
    pacman-key --populate
    pacman-key --add /open-pantheon.asc
    pacman-key --lsign-key "$(gpg --show-keys --with-colons /open-pantheon.asc | awk -F: '$1 == "fpr" && !found++ { print $10 }')"
    printf '\n[open-pantheon]\nSigLevel = Required DatabaseRequired\nServer = %s/arch/%s/$arch\n' "$url" "$channel" >> /etc/pacman.conf
    retry pacman -Syu --noconfirm hermes-streaming
    others=$(pacman -Slq open-pantheon | wc -l)
    ;;
  fedora)
    install -Dm644 /open-pantheon.asc /etc/pki/rpm-gpg/RPM-GPG-KEY-open-pantheon
    cat > /etc/yum.repos.d/open-pantheon.repo <<REPO
[open-pantheon]
name=Open Pantheon
baseurl=$url/rpm/$channel/fedora/\$releasever/\$basearch
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-open-pantheon
REPO
    retry dnf install -y --setopt=install_weak_deps=False hermes
    others=$(dnf -q repoquery --repo=open-pantheon --qf '%{name}\n' | sort -u | wc -l)
    ;;
  ubuntu)
    install -Dm644 /open-pantheon.asc /etc/apt/keyrings/open-pantheon.asc
    cat > /etc/apt/sources.list.d/open-pantheon.sources <<SOURCES
Types: deb
URIs: $url/deb/$channel
Suites: $VERSION_CODENAME
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/open-pantheon.asc
SOURCES
    retry apt-get update
    retry apt-get install -y --no-install-recommends hermes
    others=$(apt-cache pkgnames | grep -cE '^(hermes|hermes-kms-.*|gamescope-hermes)$')
    ;;
esac
# Say what went wrong: a missing library would otherwise end the test without a word.
output=$(hermes --version 2>&1) || { printf 'hermes --version failed:\n%s\n' "$output"; exit 1; }
version=$(grep -m 1 -oE 'version:? *[0-9][^ ]*' <<< "$output") ||
  { printf 'hermes --version names no version:\n%s\n' "$output"; exit 1; }
[ -n "$version" ] && [ "$others" -gt 1 ]
echo "Hermes $version starts; $others packages in the repository"
