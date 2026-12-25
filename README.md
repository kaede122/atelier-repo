# atelier-repository

Repository paket biner Atelier Workstation. Paket dan database tersedia melalui
SourceForge.

- Halaman SourceForge: <https://sourceforge.net/projects/atelier-repository/>
- Browser file: <https://sourceforge.net/projects/atelier-repository/files/>
- Kanal `common`: <https://sourceforge.net/projects/atelier-repository/files/common/x86_64/>
- Kanal `artix`: <https://sourceforge.net/projects/atelier-repository/files/artix/x86_64/>

## Setup

Unduh dan jalankan `setup.sh`:

```bash
curl -fsSL https://raw.githubusercontent.com/kaede122/atelier-repo/main/setup.sh -o setup.sh
bash ./setup.sh
```

`setup.sh` mengunduh `strap.sh` beserta file verifikasi, memeriksa signature
dan checksum, lalu menjalankan bootstrap konfigurasi repository.

## Layout

```text
atelier-repository/
├── setup.sh                 # mengunduh & menjalankan `strap.sh`.
├── strap.sh                 # bootstrap terverifikasi; disajikan raw GitHub
├── strap.sh.sig             # detached OpenPGP signature untuk strap.sh
├── strap.sh.sha256          # checksum SHA-256 untuk strap.sh
├── atelier.gpg              # public key resmi repository Atelier
├── common/x86_64/           # paket common di SourceForge (tidak di Git)
├── artix/x86_64/            # paket khusus Artix di SourceForge (tidak di Git)
└── cachyos/x86_64/          # kanal CachyOS (reserved, belum aktif)
```

## Signing key

Semua paket dan database yang dipublikasikan harus ditandatangani dengan key
resmi Atelier:

```text
DECA4D40C8F95E7445E061A289775D98EF4A4DA4
```

Public key resmi sudah ditempatkan di `atelier.gpg` pada root repository ini
dan di dalam paket `atelier-keyring`.
Paket `atelier-keyring` memasang keyring, daftar key terpercaya, dan daftar
revokasi. Paket `atelier-mirrorlist` memasang dua mirrorlist:

- `/etc/pacman.d/atelier-common-mirrorlist`
- `/etc/pacman.d/atelier-artix-mirrorlist`

Kedua mirrorlist memakai `Server` SourceForge dengan variabel `$arch`.

## Konfigurasi Pacman

Pacman memilih paket dari section repository pertama yang menyediakannya.
Karena itu section Atelier harus berada di atas section repo sistem (biasanya
`[system]`, lalu `[world]`/`[galaxy]`/`[extra]`): paket Atelier didahulukan,
sedangkan paket yang tidak ada di Atelier otomatis dicari ke repo di bawahnya.

```ini

[atelier-common]
SigLevel = Required
Include = /etc/pacman.d/atelier-common-mirrorlist

[atelier-artix]
SigLevel = Required
Include = /etc/pacman.d/atelier-artix-mirrorlist

[system]
Include = /etc/pacman.d/mirrorlist
```

Contoh di atas menempatkan section Atelier di atas `[system]`. Jangan
menaruhnya di bagian paling bawah setelah repo sistem jika ingin paket Atelier
diprioritaskan.

Untuk Arch/CachyOS, gunakan kanal `common` saja:

```ini
[atelier-common]
SigLevel = Required
Include = /etc/pacman.d/atelier-common-mirrorlist
```

Letakkan `[atelier-common]` di atas `[core]`/`[extra]` dengan aturan prioritas
yang sama.

Jangan memakai `SigLevel = Optional TrustAll`. jangan mencampurkan paket Artix ke
CachyOS atau sebaliknya.

Nilainya dapat juga ditulis manual tanpa mirrorlist untuk bootstrap sementara

```ini
[atelier-common]
SigLevel = Required
Server = https://downloads.sourceforge.net/project/atelier-repository/common/$arch
```
