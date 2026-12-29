# Paddi.net Arch Linux packages

Signed Arch Linux package repository for Paddi.net software, hosted as a static GitHub Pages site at <https://padidnet.github.io/packages-archlinux/>.

All packages, repository databases, and database files are GPG-signed. Packages and repository metadata are built and published by GitHub Actions.

## Repository key

```text
Fingerprint: AD498A4ABC52213509261D7B92BEAFCA822B21ED
Public key:  https://padidnet.github.io/packages-archlinux/padidnet.asc
```

## Install packages

### 1. Add the repository

```bash
curl -fsSL https://padidnet.github.io/packages-archlinux/padidnet.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key AD498A4ABC52213509261D7B92BEAFCA822B21ED
curl -fsSL https://padidnet.github.io/packages-archlinux/add-repo.sh | sudo bash
```

`add-repo.sh` appends this block to `/etc/pacman.conf`:

```ini
[padidnet]
SigLevel = Required
Server = https://padidnet.github.io/packages-archlinux/$arch
```

The script is idempotent. If an uncommented, active `[padidnet]` section already exists, it leaves `/etc/pacman.conf` untouched (and prints a warning if that section has no active `Server` or `Include` entry). Commented-out `#[padidnet]` examples do not count as active, so the script still adds the repository block when only a commented example is present.

You can inspect the script before running it:

```bash
curl -fsSL https://padidnet.github.io/packages-archlinux/add-repo.sh
```

### 2. Install Toloo

```bash
sudo pacman -Syu toloo-bin
```

## Packages

| Package | Source | Version |
| --- | --- | --- |
| `toloo-bin` | [`padidnet/toloo` releases](https://github.com/padidnet/toloo/releases) | Latest `v*` release tag |

## Repository layout

The published site contains real files (no symlinks):

```text
https://padidnet.github.io/packages-archlinux/
├── padidnet.asc
├── fingerprint.txt
├── add-repo.sh
├── build.json
└── x86_64/
    ├── padidnet.db
    ├── padidnet.db.sig
    ├── padidnet.files
    ├── padidnet.files.sig
    ├── SHA256SUMS
    ├── toloo-bin-0.1.0-1-x86_64.pkg.tar.zst
    └── toloo-bin-0.1.0-1-x86_64.pkg.tar.zst.sig
```

## How it is built

The workflow in `.github/workflows/publish.yml`:

1. Runs tests for `add-repo.sh` on Ubuntu.
2. Builds every `packages/*/PKGBUILD` inside `archlinux:base-devel` with `makepkg --sign`.
3. Creates and signs `padidnet.db` and `padidnet.files` with `repo-add --sign`.
4. Publishes copies named `.db`, `.files`, and `.sig` instead of `repo-add` symlinks.
5. Deploys the generated `site/` directory with GitHub Pages Actions.
6. Boots a fresh `archlinux:base` container, imports the published key, runs the published `add-repo.sh` twice to prove idempotence, and installs `toloo-bin` with `pacman -Syu toloo-bin`.

The signing private key is stored in the `GPG_PRIVATE_KEY` repository secret. The workflow checks that the imported key fingerprint matches both `key/fingerprint.txt` and `KEY_FINGERPRINT` in the workflow before signing.

### Add a package

Create `packages/<pkgname>/PKGBUILD` (plus any local files such as desktop entries) and commit it to `main`. The workflow discovers every `packages/*/PKGBUILD` and rebuilds the repository with all of them.

For a binary package, pin the upstream release URL, `pkgver`, and `sha256sums` in the `PKGBUILD`. Example: `packages/toloo-bin/PKGBUILD`.

### Update a package

Update `pkgver` and `sha256sums` in the package's `PKGBUILD`, then commit to `main` or run the `Publish package repository` workflow manually. Every build starts from a clean `site/` directory and republishes the complete repository.

### Toloo release automation

Push a `v*` tag in [`padidnet/toloo`](https://github.com/padidnet/toloo). As soon as the Linux release asset is published, its `sync-arch-package` job uses a write-enabled deploy key to check out this repository, runs `scripts/update-toloo.sh <tag>` to update `toloo-bin`'s `pkgver`, `pkgrel`, and `sha256sums`, commits the change as `padidadmin`, and pushes it to `main`. That push triggers this repository's publish workflow, which builds, signs, deploys, and verifies the updated package. macOS and Windows release builds run in parallel and do not block the Arch package update; their assets are attached to the same GitHub release when they succeed.

The Toloo update workflow can also be tested manually from the Actions tab (`Update Arch package`) with a release tag such as `v0.1.0`.

### Distro-specific repositories

Each distro gets its own repository following the same structure, for example `padidnet/packages-debian` or `padidnet/packages-fedora`, with its own signing key and GitHub Pages deployment. Paddi.net applications stay in their own repositories and publish releases that packaging repositories consume.
