#!/usr/bin/env bash
set -Eeuo pipefail
umask 022

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
EXPECTED_FPR="${ATELIER_GPG_FINGERPRINT:-DECA4D40C8F95E7445E061A289775D98EF4A4DA4}"
KEY_SPEC="${GPG_KEY_ID:-$EXPECTED_FPR}"

WORKDIR=""
fail() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [[ -n "${WORKDIR:-}" && -d "$WORKDIR" ]]; then
        rm -rf -- "$WORKDIR"
    fi
}
trap cleanup EXIT

command -v gpg >/dev/null 2>&1 || fail "gpg is required"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required"
[[ -f "$ROOT/strap.sh" ]] || fail "strap.sh not found in $ROOT"
[[ -f "$ROOT/atelier.gpg" ]] || fail "atelier.gpg not found in $ROOT"

EXPECTED_FPR="${EXPECTED_FPR^^}"
[[ "$EXPECTED_FPR" =~ ^[0-9A-F]{40}$ ]] || fail "Invalid expected fingerprint: $EXPECTED_FPR"

public_fprs="$(
    gpg --batch --with-colons --show-keys "$ROOT/atelier.gpg" 2>/dev/null \
        | awk -F: '
            $1 == "pub" { waiting = 1; next }
            waiting && $1 == "fpr" { print $10; waiting = 0 }
        '
)" || fail "Could not read public key from $ROOT/atelier.gpg"
[[ "$public_fprs" == "$EXPECTED_FPR" ]] \
    || fail "$ROOT/atelier.gpg does not contain exactly the official public key $EXPECTED_FPR"

gpg --batch --list-secret-keys "$KEY_SPEC" >/dev/null 2>&1 \
    || fail "Signing key is not available in the local keyring: $KEY_SPEC"
RESOLVED_FPR="$(
    gpg --batch --with-colons --list-secret-keys "$KEY_SPEC" 2>/dev/null \
        | awk -F: '
            $1 == "sec" { waiting = 1; next }
            waiting && $1 == "fpr" { print $10; exit }
        '
)" || fail "Could not resolve signing key: $KEY_SPEC"
[[ "$RESOLVED_FPR" == "$EXPECTED_FPR" ]] \
    || fail "Signing key resolves to $RESOLVED_FPR, expected $EXPECTED_FPR"

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/atelier-sign-strap.XXXXXX")"
tmp_signature="$WORKDIR/strap.sh.sig"
tmp_checksum="$WORKDIR/strap.sh.sha256"

gpg --batch --yes --local-user "$RESOLVED_FPR" \
    --detach-sign --output "$tmp_signature" "$ROOT/strap.sh"

status="$(gpg --batch --status-fd=1 --verify "$tmp_signature" "$ROOT/strap.sh" 2>/dev/null)" \
    || fail "Generated strap.sh signature did not verify"
awk -v expected="$RESOLVED_FPR" '
    $1 == "[GNUPG:]" && $2 == "VALIDSIG" {
        for (i = 3; i <= NF; i++) {
            if (($i "") == (expected "")) {
                found = 1
            }
        }
    }
    END { exit (found ? 0 : 1) }
' <<<"$status" || fail "Generated strap.sh signature is not from $RESOLVED_FPR"

(
    cd "$ROOT"
    LC_ALL=C sha256sum strap.sh > "$tmp_checksum"
)
install -m 0644 "$tmp_signature" "$ROOT/strap.sh.sig"
install -m 0644 "$tmp_checksum" "$ROOT/strap.sh.sha256"
printf 'Signed strap.sh with %s\n' "$RESOLVED_FPR"
