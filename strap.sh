#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

EXPECTED_FPR="DECA4D40C8F95E7445E061A289775D98EF4A4DA4"
PUBLIC_KEY_URL="https://raw.githubusercontent.com/kaede122/atelier-repo/main/atelier.gpg"
REPOSITORY_BASE_URL="https://downloads.sourceforge.net/project/atelier-repository"
PACMAN_CONF="/etc/pacman.conf"
CURL_BIN="/usr/bin/curl"
CURL_XFER_COMMAND="XferCommand = $CURL_BIN -fsSL --proto =https,http --connect-timeout 30 --max-time 3600 --retry 3 --retry-delay 2 -o %o %u"

WORKDIR=""
CONFIG_BACKUP=""
CONFIG_CHANGED=false

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    local status=$? keep_workdir=false
    trap - EXIT
    if (( status != 0 )) && [[ "$CONFIG_CHANGED" == true && -f "$CONFIG_BACKUP" ]]; then
        if cp -a -- "$CONFIG_BACKUP" "$PACMAN_CONF"; then
            printf 'Restored %s after failed setup.\n' "$PACMAN_CONF" >&2
        else
            printf 'ERROR: failed to restore %s; backup kept at %s\n' \
                "$PACMAN_CONF" "$CONFIG_BACKUP" >&2
            status=1
            keep_workdir=true
        fi
    fi
    if [[ "$keep_workdir" != true && -n "$WORKDIR" && -d "$WORKDIR" ]]; then
        rm -rf -- "$WORKDIR"
    fi
    exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -z "${BASH_SOURCE[0]:-}" || ! -f "${BASH_SOURCE[0]}" ]]; then
    die "Refusing to run from stdin. Download strap.sh to a file and run it as root."
fi
(( EUID == 0 )) || die "Run this script as root (for example: sudo bash ./strap.sh)."
[[ "$(uname -m)" == "x86_64" ]] || die "Atelier repository currently supports x86_64 only."
[[ -r "$PACMAN_CONF" ]] || die "Pacman configuration not found: $PACMAN_CONF"

for tool in pacman pacman-conf pacman-key gpg curl awk; do
    command -v "$tool" >/dev/null 2>&1 || die "Required command not found: $tool"
done
[[ -x "$CURL_BIN" ]] || die "Required curl binary not found: $CURL_BIN"

is_artix=false
if [[ -f /etc/artix-release ]]; then
    is_artix=true
elif [[ -r /etc/os-release ]]; then
    os_id="$(awk -F= '$1 == "ID" { gsub(/^"|"$/, "", $2); print $2; exit }' /etc/os-release)"
    os_like="$(awk -F= '$1 == "ID_LIKE" { gsub(/^"|"$/, "", $2); print $2; exit }' /etc/os-release)"
    if [[ "$os_id" == "artix" || "$os_id" == "atelier" || " $os_like " == *" artix "* ]]; then
        is_artix=true
    fi
fi

WORKDIR="$(mktemp -d /tmp/atelier-strap.XXXXXX)"
chmod 0700 "$WORKDIR"
CONFIG_BACKUP="$WORKDIR/pacman.conf.original"
cp -a -- "$PACMAN_CONF" "$CONFIG_BACKUP"

# Remove existing Atelier sections so the managed copies can be inserted in
# the highest repository-priority position. Collapse blank lines left behind
# to keep repeated runs byte-identical.
strip_atelier_sections() {
    local input="$1"
    awk '
        function section_name(line, value) {
            value = line
            sub(/^[[:space:]]*\[/, "", value)
            sub(/\].*$/, "", value)
            return value
        }
        /^[[:space:]]*\[[^]]+\][[:space:]]*(#.*)?$/ {
            name = section_name($0)
            skip = (name == "atelier-common" || name == "atelier-artix" || name == "atelier-cachyos")
        }
        skip { next }
        {
            if ($0 ~ /^[[:space:]]*$/) {
                if (last_blank) {
                    next
                }
                last_blank = 1
            } else {
                last_blank = 0
            }
            print
        }
    ' "$input"
}

print_atelier_sections() {
    local include_mirrorlists="$1"
    local path first=true
    for channel in atelier-common atelier-artix; do
        if [[ "$channel" == "atelier-artix" && "$is_artix" != true ]]; then
            continue
        fi
        path="${channel#atelier-}"
        if [[ "$first" == true ]]; then
            first=false
        else
            printf '\n'
        fi
        printf '[%s]\n' "$channel"
        printf 'SigLevel = Required\n'
        if [[ "$include_mirrorlists" == true ]]; then
            printf 'Include = /etc/pacman.d/atelier-%s-mirrorlist\n' "$path"
        else
            printf 'Server = %s/%s/$arch\n' "$REPOSITORY_BASE_URL" "$path"
        fi
    done
}

# Pacman resolves packages from the first repository section that provides
# them. Insert the Atelier sections before the first non-[options] section
# (normally [system]) so Atelier packages take priority while missing packages
# still fall back to the system, galaxy, extra, and remaining sections below.
insert_atelier_sections() {
    local base="$1"
    local sections="$2"
    local output="$3"

    awk -v sections_file="$sections" '
        function section_name(line, value) {
            value = line
            sub(/^[[:space:]]*\[/, "", value)
            sub(/\].*$/, "", value)
            return value
        }
        BEGIN {
            while ((getline line < sections_file) > 0) {
                block[++block_count] = line
            }
            close(sections_file)
        }
        { lines[++line_count] = $0 }
        END {
            insert_before = line_count + 1
            for (i = 1; i <= line_count; i++) {
                if (lines[i] ~ /^[[:space:]]*\[[^]]+\][[:space:]]*(#.*)?$/ &&
                    section_name(lines[i]) != "options") {
                    insert_before = i
                    break
                }
            }
            last = insert_before - 1
            while (last > 0 && lines[last] ~ /^[[:space:]]*$/) {
                last--
            }
            for (i = 1; i <= last; i++) {
                print lines[i]
            }
            if (last > 0) {
                print ""
            }
            for (i = 1; i <= block_count; i++) {
                print block[i]
            }
            first = insert_before
            while (first <= line_count && lines[first] ~ /^[[:space:]]*$/) {
                first++
            }
            if (first <= line_count) {
                print ""
                for (i = first; i <= line_count; i++) {
                    print lines[i]
                }
            }
        }
    ' "$base" > "$output"
}

ensure_curl_xfercommand() {
    local input="$1"
    local output="$2"

    # libalpm derives the signature URL from curl's effective URL. SourceForge
    # redirects signed downloads to a mirror URL with a query string, so the
    # built-in downloader would append ".sig" after that query string. An
    # explicit curl XferCommand keeps the signature URL intact. Preserve any
    # XferCommand the administrator already configured in [options].
    awk -v xfer="$CURL_XFER_COMMAND" '
        { lines[NR] = $0 }
        END {
            opt_start = 0
            opt_end = NR + 1
            for (i = 1; i <= NR; i++) {
                if (lines[i] ~ /^[[:space:]]*\[[^]]+\][[:space:]]*(#.*)?$/) {
                    name = lines[i]
                    sub(/^[[:space:]]*\[/, "", name)
                    sub(/\].*$/, "", name)
                    if (!opt_start && name == "options") {
                        opt_start = i
                    } else if (opt_start) {
                        opt_end = i
                        break
                    }
                }
            }
            if (!opt_start) {
                print "ERROR: [options] section not found in pacman configuration" > "/dev/stderr"
                exit 2
            }

            has_xfer = 0
            for (i = opt_start + 1; i < opt_end; i++) {
                if (tolower(lines[i]) ~ /^[[:space:]]*xfercommand[[:space:]]*=/) {
                    has_xfer = 1
                }
            }

            for (i = 1; i <= NR; i++) {
                print lines[i]
                if (i == opt_start && !has_xfer) {
                    print "# Atelier: follow sourceforge download redirects for signed repository files."
                    print xfer
                }
            }
        }
    ' "$input" > "$output"
}

write_atelier_config() {
    local output="$1"
    local include_mirrorlists="$2"
    local stripped="$WORKDIR/pacman.conf.stripped"
    local trimmed="$WORKDIR/pacman.conf.trimmed"
    local with_xfer="$WORKDIR/pacman.conf.with-xfer"
    local sections="$WORKDIR/pacman.conf.atelier-sections"

    strip_atelier_sections "$PACMAN_CONF" > "$stripped"
    # Drop trailing blank lines from the existing body so repeated runs produce
    # byte-identical configuration files.
    awk '
        { lines[NR] = $0 }
        END {
            last = NR
            while (last > 0 && lines[last] ~ /^[[:space:]]*$/) {
                last--
            }
            for (i = 1; i <= last; i++) {
                print lines[i]
            }
        }
    ' "$stripped" > "$trimmed"
    ensure_curl_xfercommand "$trimmed" "$with_xfer" || return 1
    print_atelier_sections "$include_mirrorlists" > "$sections" || return 1
    insert_atelier_sections "$with_xfer" "$sections" "$output" || return 1
}

printf 'Verifying Atelier signing key from %s\n' "$PUBLIC_KEY_URL"
key_input="$WORKDIR/atelier-key.input"
curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 2 \
    --connect-timeout 15 --max-time 90 \
    -A 'atelier-strap/1.0' -o "$key_input" "$PUBLIC_KEY_URL" \
    || die "Failed to download Atelier public key"
[[ -s "$key_input" ]] || die "Downloaded Atelier public key is empty"

verify_home="$WORKDIR/verify-gnupg"
install -d -m 0700 "$verify_home"
GNUPGHOME="$verify_home" gpg --batch --quiet --import "$key_input" 2>/dev/null \
    || die "Downloaded Atelier key is not a valid OpenPGP key"

mapfile -t primary_fingerprints < <(
    GNUPGHOME="$verify_home" gpg --batch --with-colons --list-keys 2>/dev/null \
        | awk -F: '
            $1 == "pub" { waiting = 1; next }
            waiting && $1 == "fpr" { print $10; waiting = 0 }
        '
)
(( ${#primary_fingerprints[@]} == 1 )) \
    || die "Expected exactly one primary public key, found ${#primary_fingerprints[@]}"
[[ "${primary_fingerprints[0]^^}" == "$EXPECTED_FPR" ]] \
    || die "Public key fingerprint mismatch: got ${primary_fingerprints[0]}, expected $EXPECTED_FPR"

verified_key="$WORKDIR/atelier-public.asc"
GNUPGHOME="$verify_home" gpg --batch --armor --export "$EXPECTED_FPR" > "$verified_key" 2>/dev/null
[[ -s "$verified_key" ]] || die "Could not export verified Atelier public key"
printf 'Public key fingerprint verified: %s\n' "$EXPECTED_FPR"

printf 'Trusting the verified key in the pacman keyring\n'
pacman-key --init
pacman-key --add "$verified_key" >/dev/null
pacman-key --list-keys "$EXPECTED_FPR" >/dev/null 2>&1 \
    || die "Verified key was not imported into the pacman keyring"
pacman-key --lsign-key "$EXPECTED_FPR" >/dev/null
pacman_gpgdir="$(pacman-conf --config "$PACMAN_CONF" gpgdir 2>/dev/null || true)"
[[ -n "$pacman_gpgdir" ]] || pacman_gpgdir="/etc/pacman.d/gnupg"
printf '%s:4:\n' "$EXPECTED_FPR" \
    | gpg --homedir "$pacman_gpgdir" --batch --import-ownertrust
pacman-key --updatedb

# The package keyring still owns long-term trust management. The local
# signature above only bootstraps verification of the signed packages below.
bootstrap_conf="$WORKDIR/bootstrap-pacman.conf"
write_atelier_config "$bootstrap_conf" false

printf 'Installing signed atelier-keyring and atelier-mirrorlist packages\n'
pacman --config "$bootstrap_conf" -Sy --needed --noconfirm \
    atelier-keyring atelier-mirrorlist

[[ -r /etc/pacman.d/atelier-common-mirrorlist ]] \
    || die "Package atelier-mirrorlist did not install atelier-common-mirrorlist"
if [[ "$is_artix" == true ]]; then
    [[ -r /etc/pacman.d/atelier-artix-mirrorlist ]] \
        || die "Package atelier-mirrorlist did not install atelier-artix-mirrorlist"
fi

# Re-apply the installed keyring's own trust definitions and make sure the
# pinned key remains the one used for signature verification.
pacman-key --populate atelier >/dev/null
pacman-key --list-keys "$EXPECTED_FPR" >/dev/null 2>&1 \
    || die "Pinned Atelier key disappeared from the pacman keyring"

final_conf="$WORKDIR/final-pacman.conf"
write_atelier_config "$final_conf" true
if ! cmp -s "$final_conf" "$PACMAN_CONF"; then
    install -m 0644 "$final_conf" "$PACMAN_CONF"
    CONFIG_CHANGED=true
fi

printf 'Refreshing package databases through the installed Atelier mirrorlists\n'
pacman -Sy --noconfirm

CONFIG_CHANGED=false
if [[ "$is_artix" == true ]]; then
    configured_repositories='[atelier-common], [atelier-artix]'
else
    configured_repositories='[atelier-common]'
fi
printf 'Atelier repository configured for this system: %s\n' "$configured_repositories"
printf 'Pinned signing key: %s\n' "$EXPECTED_FPR"
printf 'Run a full system upgrade with "pacman -Syu" when convenient.\n'
