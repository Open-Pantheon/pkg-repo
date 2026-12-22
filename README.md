# Open Pantheon packages

Signed pacman, dnf and apt repositories for Open Pantheon's software, so that a
system's normal updates include it. Today that is
[Hermes](https://github.com/Open-Pantheon/Hermes), its
[Hermes-KMS](https://github.com/Open-Pantheon/Hermes-KMS) display driver and its
[Gamescope](https://github.com/Open-Pantheon/hermescope).

| System | Channel folder |
| --- | --- |
| Arch, CachyOS | `arch/stable/x86_64` |
| Fedora 43, 44, 45 | `rpm/stable/fedora/<release>/x86_64` |
| Ubuntu 24.04 (`noble`), 26.04 (`resolute`) | `deb/stable` |
| Debian testing, PikaOS 4 | `deb/stable`, suite `resolute` |

`testing` in place of `stable` also gets pre-releases. Hermes' install script
sets up `stable`; [`tests/client.sh`](tests/client.sh) shows the same steps by hand.

## How it works

Every hour the [Publish](.github/workflows/publish.yml) workflow looks at the
releases named in [`sources.conf`](sources.conf). When something changed, it:

1. downloads the packages and checks them against GitHub's SHA-256 digests;
2. builds and signs the repositories in a container without network access;
3. installs Hermes from the result on Arch, Fedora and Ubuntu;
4. publishes to GitHub Pages, only if all of that worked.

To publish right away, or after changing these scripts, run the workflow by hand.
Until `open-pantheon.asc` is committed, the workflow stops without doing anything.
GitHub turns off the hourly run after 60 days without a commit here. It sends an
email first; the workflow's page has the button to turn it on again.

## Setting it up

1. **Key.** On your own computer, run `./create-key.sh ~/open-pantheon-key`. Then:
   - commit `open-pantheon.asc` here, and paste it into `PACKAGE_REPO_KEY` in Hermes' `scripts/install.sh`;
   - store `ci-signing-subkey.asc` as the secret `SIGNING_SUBKEY` of an
     environment called `signing` that only the `main` branch can use, then delete the file;
   - keep `primary-key.backup.gpg` and `revocation.asc` offline, in two places.
2. **Address.** Add a DNS record `pkgs.mroz.dev.br CNAME open-pantheon.github.io`.
   In this repository's Pages settings, choose GitHub Actions as the source, set
   the custom domain and enforce HTTPS.
3. **First run.** Start the Publish workflow and open `https://pkgs.mroz.dev.br/sources.txt`.
4. **Second address.** Set up the mirror below.
5. **Installer.** Only now merge the key into Hermes, so nobody gets an address that does not answer.

## The mirror

pacman stops a whole system update when it cannot reach one repository, so Arch
systems get a second address. The mirror fetches from the main address by
itself; nothing needs access to the server.

It accepts only a file list signed with the project's key, and switches to a new
version in one step. It needs `curl`, `gpgv` and systemd. As root, from a
checkout of this repository:

```bash
useradd --system --home-dir /srv/pkg-repo --create-home --shell /usr/sbin/nologin pkg-repo
chmod 755 /srv/pkg-repo
install -d /etc/pkg-repo
gpg --dearmor < open-pantheon.asc > /etc/pkg-repo/open-pantheon.gpg
install -m755 mirror/pkg-repo-mirror /usr/local/bin/
install -m644 mirror/pkg-repo-mirror.{service,timer} /etc/systemd/system/
systemctl daemon-reload
systemctl start pkg-repo-mirror.service
systemctl enable --now pkg-repo-mirror.timer
```

Then serve `/srv/pkg-repo/current` at `pkgs2.mroz.dev.br`. Point its DNS
record straight at the server, without a proxy such as Cloudflare's: a cache in
between can hand out an old index with new packages. With nginx:

```nginx
server {
    listen 80;
    listen 443 ssl;
    server_name pkgs2.mroz.dev.br;
    ssl_certificate /etc/letsencrypt/live/pkgs2.mroz.dev.br/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/pkgs2.mroz.dev.br/privkey.pem;

    location /.well-known/acme-challenge/ {
        root /var/www/html;
    }

    location / {
        root /srv/pkg-repo/current;
        limit_except GET { deny all; }
    }
}
```

The certificate comes first, with only `listen 80` in place:
`certbot certonly --webroot -w /var/www/html -d pkgs2.mroz.dev.br --deploy-hook 'systemctl reload nginx'`.

`journalctl -u pkg-repo-mirror` shows what it did.

## If the signing key leaks

Restore the primary key on your computer, in two steps:

```bash
gpg --decrypt --output primary-key.asc primary-key.backup.gpg
gpg --import primary-key.asc
```

Revoke the subkey with `gpg --edit-key`, add a new one, and replace the secret,
`open-pantheon.asc` here and the key in Hermes' installer. Installed systems get the new
key when their users run the installer again; until then their updates from this
repository stop.

## Tests

```bash
tests/mirror.sh            # the mirror, against a local server
tests/install.sh site      # installs from a built site; needs Docker
```
