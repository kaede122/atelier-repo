# atelier-repository

Panduan konfigurasi, layout, dan bootstrap untuk repository paket Atelier.

**Paket binary, database Pacman, signature, dan checksum di-hosting di
SourceForge — bukan di repositori Git ini.** Git hanya menyimpan dokumentasi,
layout, `strap.sh`, public key, dan script penandatanganan bootstrap.

- Halaman SourceForge: <https://sourceforge.net/projects/atelier-repository/>
- Browser file: <https://sourceforge.net/projects/atelier-repository/files/>
- Kanal `common`: <https://sourceforge.net/projects/atelier-repository/files/common/x86_64/>
- Kanal `artix`: <https://sourceforge.net/projects/atelier-repository/files/artix/x86_64/>

## Status bootstrap

`strap.sh`, `scripts/sign-strap.sh`, `atelier.gpg`, `strap.sh.sig`, dan
`strap.sh.sha256` sudah tersedia. `atelier.gpg` berisi public key resmi
`DECA4D40C8F95E7445E061A289775D98EF4A4DA4` dan fingerprint-nya sudah
diverifikasi. `strap.sh.sig` sudah dibuat dengan key resmi dan terverifikasi
terhadap fingerprint tersebut; `strap.sh.sha256` cocok dengan `strap.sh`.
Paket `atelier-keyring` dan `atelier-mirrorlist` sudah ditandatangani dan
dipublikasikan ke SourceForge `common/x86_64` (70 paket); kanal `artix/x86_64`
juga sudah berisi 13 paket bertanda tangan. Database, signature, dan
`SHA256SUMS` remote kedua kanal sudah diverifikasi. Penerbitan file-file
bootstrap ini ke GitHub masih tertunda sampai perubahan di-commit dan di-push.
Jangan mengisi `atelier.gpg` dengan key uji atau membuat `strap.sh.sig` palsu.

## Layout

```text
atelier-repository/
├── strap.sh                 # bootstrap terverifikasi; disajikan raw GitHub
├── strap.sh.sig             # detached OpenPGP signature untuk strap.sh
├── strap.sh.sha256          # checksum SHA-256 untuk strap.sh
├── atelier.gpg              # public key resmi repository Atelier
├── scripts/sign-strap.sh    # penandatanganan ulang strap.sh dengan key resmi
├── common/x86_64/           # paket common di SourceForge (tidak di Git)
├── artix/x86_64/            # paket khusus Artix di SourceForge (tidak di Git)
└── cachyos/x86_64/          # kanal CachyOS (reserved, belum aktif)
```

`.gitkeep` menjaga struktur direktori yang kosong di Git dan bukan database
Pacman. Paket, database, signature, dan checksum di-directory kanal diabaikan
oleh `.gitignore`.

## Signing key

Semua paket dan database yang dipublikasikan harus ditandatangani dengan key
resmi Atelier:

```text
DECA4D40C8F95E7445E061A289775D98EF4A4DA4
```

Public key resmi sudah ditempatkan di `atelier.gpg` pada root repository ini
dan di dalam paket `atelier-keyring` (lihat Status bootstrap). Private key
tidak pernah disimpan di Git, paket, artifact, atau log.

Paket `atelier-keyring` memasang keyring, daftar key tepercaya, dan daftar
revokasi. Paket `atelier-mirrorlist` memasang dua mirrorlist:

- `/etc/pacman.d/atelier-common-mirrorlist`
- `/etc/pacman.d/atelier-artix-mirrorlist`

Kedua mirrorlist memakai `Server` SourceForge dengan variabel `$arch`.

## Bootstrap dengan `strap.sh`

`strap.sh` disajikan utama dari GitHub raw:

```text
https://raw.githubusercontent.com/kaede122/atelier-repo/main/strap.sh
```

Script tersebut:

1. memeriksa host `x86_64` dan deteksi varian Artix/Atelier;
2. mengunduh `atelier.gpg` dari GitHub raw dan memverifikasi fingerprint
   `DECA4D40C8F95E7445E061A289775D98EF4A4DA4` sebelum key dipercaya;
3. mengimpor dan melokalkan key hanya di keyring pacman;
4. menambahkan `XferCommand` curl di bagian `[options]` `pacman.conf` bila
   belum ada `XferCommand` lain. Ini wajib karena redirect SourceForge membuat
   downloader bawaan pacman 7.1.0 menyusun URL `.sig` setelah query string;
5. memasang paket bertanda tangan `atelier-keyring` dan
   `atelier-mirrorlist` dari SourceForge dengan konfigurasi sementara memakai
   `Server` langsung dan `SigLevel = Required`;
6. beralih ke konfigurasi permanen yang memakai
   `Include = /etc/pacman.d/atelier-common-mirrorlist` (dan mirrorlist Artix
   untuk host Artix/Atelier). Section `[atelier-common]`/`[atelier-artix]`
   disisipkan sebelum section repository pertama (biasanya `[system]`) agar
   paket Atelier didahulukan, sedangkan paket yang tidak ada di Atelier tetap
   diambil dari `[system]`/`[world]`/`[galaxy]`/`[extra]` di bawahnya; section
   Atelier lama dihapus lebih dulu sehingga tidak duplikat dan idempoten;
7. memulihkan `/etc/pacman.conf` bila refresh database final gagal.

`strap.sh` menolak dijalankan dari stdin/pipe. **Jangan** memakai
`curl ... | sudo bash`. Unduh file, verifikasi signature dan checksum, lalu
jalankan:

```bash
curl -fsSLO https://raw.githubusercontent.com/kaede122/atelier-repo/main/atelier.gpg
curl -fsSLO https://raw.githubusercontent.com/kaede122/atelier-repo/main/strap.sh
curl -fsSLO https://raw.githubusercontent.com/kaede122/atelier-repo/main/strap.sh.sig
curl -fsSLO https://raw.githubusercontent.com/kaede122/atelier-repo/main/strap.sh.sha256

verify_home="$(mktemp -d)"
gpg --homedir "$verify_home" --batch --import atelier.gpg
key_fpr="$(gpg --homedir "$verify_home" --batch --with-colons --list-keys \
  | awk -F: '$1 == "pub" { want = 1; next }
             want && $1 == "fpr" { print $10; exit }')"
[[ "$key_fpr" == "DECA4D40C8F95E7445E061A289775D98EF4A4DA4" ]] \
  || { echo "Atelier public key fingerprint mismatch" >&2; false; }
gpg --homedir "$verify_home" --batch --verify strap.sh.sig strap.sh
rm -rf "$verify_home"
sha256sum -c strap.sh.sha256
sudo bash ./strap.sh
```

Pemeriksaan fingerprint di atas wajib berhasil sebelum signature `strap.sh.sig`
dipercaya. `strap.sh` sendiri melakukan verifikasi fingerprint yang sama saat
mengunduh `atelier.gpg` dari GitHub raw.

`scripts/sign-strap.sh` dipakai oleh pemegang private key resmi untuk membuat
ulang `strap.sh.sig` dan `strap.sh.sha256` setelah `strap.sh` berubah. Script
memeriksa bahwa `atelier.gpg` berisi tepat public key resmi, menolak key
signing selain fingerprint resmi, memverifikasi signature yang baru dibuat,
lalu memperbarui kedua file secara atomik.

## Konfigurasi Pacman

Pacman memilih paket dari section repository pertama yang menyediakannya.
Karena itu section Atelier harus berada di atas section repo sistem (biasanya
`[system]`, lalu `[world]`/`[galaxy]`/`[extra]`): paket Atelier didahulukan,
sedangkan paket yang tidak ada di Atelier otomatis dicari ke repo di bawahnya.
`strap.sh` menyisipkan kedua section tersebut tepat sebelum section repo
pertama dan menghapus salinan lama agar tidak duplikat; `[options]` tetap di
paling atas.

Untuk Artix/Atelier Workstation (termasuk `XferCommand` wajib di `[options]`
agar signature SourceForge dapat diunduh; `curl` harus terpasang):

```ini
[options]
XferCommand = /usr/bin/curl -fsSL --proto =https,http --connect-timeout 30 --max-time 3600 --retry 3 --retry-delay 2 -o %o %u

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

Jangan memakai `SigLevel = Optional TrustAll`. Jangan menambahkan
`[atelier-cachyos]` sebelum direktori dan paket kanal tersebut benar-benar
aktif, bertanda tangan, dan terverifikasi; jangan mencampurkan paket Artix ke
CachyOS atau sebaliknya.

Nilainya dapat juga ditulis manual tanpa mirrorlist untuk bootstrap sementara
(tetap dengan `XferCommand` yang sama di `[options]`):

```ini
[atelier-common]
SigLevel = Required
Server = https://downloads.sourceforge.net/project/atelier-repository/common/$arch
```

## Aturan publikasi

1. Bangun paket di `atelier-pkgs`.
2. Gunakan nama arsip yang aman untuk SourceForge: epoch `:` pada nama file
   dinormalisasi menjadi `_`, misalnya `pahole-1_1.32-3-x86_64.pkg.tar.zst`.
   Metadata versi dan database tetap memakai `1:...`; `%FILENAME%` database
   harus cocok dengan nama arsip nyata.
3. Tanda tangani setiap paket dan database dengan key resmi. Tidak boleh ada
   unggahan unsigned ke staging maupun production.
4. Unggah paket beserta `.sig` lebih dulu; verifikasi unduhan. Unggah database,
   `.files`, semua `.sig` metadata, dan `SHA256SUMS` terakhir; verifikasi lagi.
5. Jangan commit paket, database, signature, atau checksum biner ke Git ini.
6. Jangan menaruh source tree atau PKGBUILD di sini; keduanya ada di
   `atelier-pkgs`.
