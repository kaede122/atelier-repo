# atelier-repository

Documentation and directory structure for the Atelier package repository.

**Binary packages, Pacman databases, signatures, and checksums are hosted on
SourceForge — not in this Git repository.**

- SourceForge project: <https://sourceforge.net/projects/atelier-repository/>
- Download browser: <https://sourceforge.net/projects/atelier-repository/files/>
- Artix x86_64 files: <https://sourceforge.net/projects/atelier-repository/files/artix/x86_64/>

GitHub stores only the documentation, landing page, and layout. Root-level
package artifacts are excluded by `.gitignore`.

## Directory layout

```text
atelier-repository/
├── common/x86_64/   # shared packages; only truly compatible packages (reserved)
├── cachyos/x86_64/  # Atelier CachyOS packages (reserved)
└── artix/x86_64/    # Atelier Artix packages (published on SourceForge)
```

The `.gitkeep` files preserve empty directory structure in Git. They are not
Pacman databases.

## Pacman configuration (Artix)

The `atelier-artix` channel is hosted on SourceForge:

```ini
[atelier-artix]
SigLevel = Optional TrustAll
Server = https://downloads.sourceforge.net/project/atelier-repository/artix/x86_64
```

Published packages currently include:

- `linux-cachyos` and `linux-cachyos-headers`
- `linux-cachyos-lts` and `linux-cachyos-lts-headers`
- `linux-cachyos-bore` and `linux-cachyos-bore-headers`
- `pahole` and `ostra-cg`

Packages and databases are currently unsigned, so `Optional TrustAll` is needed.
Switch to `Required` after package and database signing is enabled.

The `common` and `cachyos` channels are reserved in the layout but are not yet
published on SourceForge.

## GitHub Pages (landing page only)

The workflow in `.github/workflows/pages.yml` can publish this repository's
root `index.html` as a landing page that links to SourceForge. To enable it,
configure **Settings → Pages → Build and deployment → GitHub Actions**.
GitHub Pages is not used to serve packages or Pacman databases.

## Publishing packages

1. Build packages in the separate `atelier-pkgs` repository.
2. Use SourceForge-safe archive names. SourceForge does not allow `:` in file
   names, so epoch package archives use `_`, for example
   `pahole-1_1.32-3-x86_64.pkg.tar.zst`.
3. Generate the Pacman database locally with `repo-add` from those exact archive
   names so `%FILENAME%` entries match what is uploaded.
4. Generate `SHA256SUMS` for the uploaded package files.
5. Upload packages, `atelier-artix.db*`, `atelier-artix.files*`, and
   `SHA256SUMS` to the matching SourceForge directory.
6. Do not commit package artifacts. `.gitignore` excludes packages, databases,
   signatures, checksums, and partial downloads.

## Important

- Do not place source trees or PKGBUILDs here; those belong in `atelier-pkgs`.
- Keep common packages genuinely compatible across both systems.
- Do not mix Artix and CachyOS binary packages.
- Publish complete directories only after package and database files are ready.
