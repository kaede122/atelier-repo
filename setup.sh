#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

readonly BASE_URL="https://raw.githubusercontent.com/kaede122/atelier-repo/main"
readonly EXPECTED_FPR="DECA4D40C8F95E7445E061A289775D98EF4A4DA4"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

for tool in curl gpg sha256sum awk; do
    command -v "$tool" >/dev/null 2>&1 || die "Required command not found: $tool"
done

workdir="$(mktemp -d "${TMPDIR:-/tmp}/atelier-setup.XXXXXX")"
trap 'rm -rf -- "$workdir"' EXIT

cd "$workdir"
for file in atelier.gpg strap.sh strap.sh.sig strap.sh.sha256; do
    curl --proto '=https' --tlsv1.2 -fsSL --retry 3 \
        "$BASE_URL/$file" -o "$file" \
        || die "Failed to download $file"
done

verify_home="$workdir/gnupg"
mkdir -m 0700 "$verify_home"
gpg --homedir "$verify_home" --batch --import atelier.gpg \
    >/dev/null 2>&1 || die "Could not import Atelier public key"

key_fpr="$(
    gpg --homedir "$verify_home" --batch --with-colons --fingerprint \
        | awk -F: '$1 == "fpr" { print toupper($10); exit }'
)"
[[ "$key_fpr" == "$EXPECTED_FPR" ]] \
    || die "Atelier public key fingerprint mismatch"

gpg --homedir "$verify_home" --batch --verify strap.sh.sig strap.sh \
    || die "strap.sh signature verification failed"
sha256sum --check strap.sh.sha256 \
    || die "strap.sh checksum verification failed"

printf '\nVerification passed. Starting Atelier bootstrap...\n'
if (( EUID == 0 )); then
    bash ./strap.sh
else
    command -v sudo >/dev/null 2>&1 || die "sudo is required to run strap.sh"
    sudo bash ./strap.sh
fi
