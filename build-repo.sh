#!/usr/bin/env bash
# Turns a folder of release packages into signed pacman, dnf and apt
# repositories that any static web server can host.
#
#   build-repo.sh <packages-dir> <site-dir> <channel>
#
# SIGNING_KEY  fingerprint of the signing key in the current GnuPG keyring
#
# Needs: gnupg, pacman-package-manager, makepkg and libarchive-tools (repo-add), createrepo-c, rpm, apt-utils.
set -euo pipefail

packages=$(realpath "$1") site=$2 channel=$3
: "${SIGNING_KEY:?}"
name=open-pantheon
fedora_releases=(43 44 45)
declare -A ubuntu_suites=([24.04]=noble [26.04]=resolute)

mkdir -p "$site"
site=$(realpath "$site")
sign() { gpg --batch --yes --local-user "$SIGNING_KEY" "$@"; }
find_packages() { find "$packages" -type f "$@" -print0; }

build_arch() {
  local dir=$site/arch/$channel/x86_64 link
  mkdir -p "$dir"
  find_packages -name '*.pkg.tar.zst' | xargs -0r cp -t "$dir"
  (
    cd "$dir"
    for package in *.pkg.tar.zst; do sign --detach-sign "$package"; done
    repo-add --quiet --sign --key "$SIGNING_KEY" "$name.db.tar.gz" ./*.pkg.tar.zst
    # Static hosts do not all follow links.
    for link in "$name".{db,files}{,.sig}; do
      [ ! -L "$link" ] || cp --remove-destination "$(readlink "$link")" "$link"
    done
    rm -f ./*.old ./*.old.sig
  )
}

build_fedora() {
  local release dir
  for release in "${fedora_releases[@]}"; do
    dir=$site/rpm/$channel/fedora/$release/x86_64
    mkdir -p "$dir"
    find_packages -name "*.fc$release.x86_64.rpm" | xargs -0r cp -t "$dir"
    # One noarch build serves every release.
    find_packages -name '*.noarch.rpm' | xargs -0r cp -t "$dir"
    rpmsign --define "_gpg_name $SIGNING_KEY" --define "_openpgp_sign_id $SIGNING_KEY" --addsign "$dir"/*.rpm > /dev/null
    createrepo_c --quiet "$dir"
    sign --armor --detach-sign "$dir/repodata/repomd.xml"
  done
}

build_ubuntu() {
  local root=$site/deb/$channel version suite index
  for version in "${!ubuntu_suites[@]}"; do
    suite=${ubuntu_suites[$version]}
    index=dists/$suite/main/binary-amd64
    mkdir -p "$root/pool/$suite" "$root/$index"
    find_packages -name "*_ubuntu${version}_amd64.deb" | xargs -0r cp -t "$root/pool/$suite"
    # The others are not tied to a release; apt checks what they need.
    find_packages -name '*.deb' ! -name '*_ubuntu*' | xargs -0r cp -t "$root/pool/$suite"
    (
      cd "$root"
      apt-ftparchive packages "pool/$suite" > "$index/Packages"
      gzip -9kf "$index/Packages"
      rm -f "dists/$suite"/{Release,InRelease}
      apt-ftparchive \
        -o "APT::FTPArchive::Release::Origin=Open Pantheon" \
        -o "APT::FTPArchive::Release::Label=Open Pantheon" \
        -o "APT::FTPArchive::Release::Suite=$suite" \
        -o "APT::FTPArchive::Release::Codename=$suite" \
        -o "APT::FTPArchive::Release::Components=main" \
        -o "APT::FTPArchive::Release::Architectures=amd64" \
        release "dists/$suite" > Release.tmp
      sign --clearsign --output "dists/$suite/InRelease" Release.tmp
      mv Release.tmp "dists/$suite/Release"
    )
  done
}

# A package that fits none of the lists above would silently be missing.
check_all_placed() {
  local package missing=0
  while IFS= read -r -d '' package; do
    if [ -z "$(find "$site" -path "*/$channel/*" -name "$(basename "$package")" -print -quit)" ]; then
      echo "no place in the repository for $(basename "$package")" >&2
      missing=1
    fi
  done < <(find "$packages" -type f -print0)
  return "$missing"
}

build_arch
build_fedora
build_ubuntu
check_all_placed
