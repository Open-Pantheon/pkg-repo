# Open Pantheon packages

This repository provides Linux packages for
[Hermes](https://github.com/Open-Pantheon/Hermes), the
[Hermes-KMS](https://github.com/Open-Pantheon/Hermes-KMS) virtual display driver,
and Open Pantheon's [version of Gamescope](https://github.com/Open-Pantheon/hermescope).
You can update them alongside the rest of your system through pacman, DNF, or APT.

## Channels

| Channel | Hermes | Hermes-KMS |
| --- | --- | --- |
| `stable` | Latest stable release | Latest stable release |
| `testing` | Newest versioned release, including pre-releases | Newest versioned release, including pre-releases |
| `nightly` | Rolling build from Hermes main | Latest stable release |

All three use the same `hermes-nightly` Gamescope build. The publisher checks
hourly. Nightlies are experimental and can break between updates.

To opt in, edit the existing Open Pantheon repository entry. Replace the
channel in the URL, keeping the signing key and signature checks unchanged.
Use only one channel at a time.

| Manager | Nightly URL | Refresh and upgrade |
| --- | --- | --- |
| pacman | `https://pkgs.mroz.dev.br/arch/nightly/$arch` | `sudo pacman -Syu hermes-streaming` |
| DNF | `https://pkgs.mroz.dev.br/rpm/nightly/fedora/$releasever/$basearch` | `sudo dnf upgrade --refresh hermes` |
| APT | `https://pkgs.mroz.dev.br/deb/nightly` | `sudo apt update && sudo apt install hermes` |

To leave nightly, restore the previous URL and refresh the package database.
If the installed build is newer, explicitly downgrade Hermes or wait for a
higher stable version. Changing the URL alone does not downgrade it.
