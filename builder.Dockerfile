FROM ubuntu:26.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gnupg pacman-package-manager makepkg libarchive-tools createrepo-c rpm apt-utils python3 zstd xz-utils gpgv >/dev/null && rm -rf /var/lib/apt/lists/*
