#!/usr/bin/env bash
# audit_release_assets.sh — reject commercial game data in a release bundle.
#
# Usage:
#   tools/audit_release_assets.sh [version] [dist_dir]
#
# Defaults: version 1.0.3, dist_dir dist/FALLOUT2
#
# The audit is intentionally strict: the release directory must contain only
# the PS2 executable, boot/config documentation, licenses and checksums. Any
# Fallout data file (DAT/MVE/ACM/FRM/PRO/INT/MSG/SAV, etc.) or audio file is
# treated as a packaging error, even if it is small or renamed.

set -euo pipefail

VERSION="${1:-1.0.3}"
DIST_DIR="${2:-dist/FALLOUT2}"

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

fail() {
    echo -e "${RED}[audit] ERROR: $*${NC}" >&2
    exit 1
}

echo "[audit] Release directory: ${DIST_DIR}"
echo "[audit] Version: ${VERSION}"

if [[ ! -d "${DIST_DIR}" ]]; then
    fail "release directory not found: ${DIST_DIR}"
fi

# 1. Required production files. The ELF and licenses must be present even if
#    the caller is auditing an unpacked ZIP rather than the build tree.
for req in \
    "FALLOUT2.ELF" \
    "SYSTEM.CNF" \
    "README_PS2.txt" \
    "LICENSE.md" \
    "THIRD_PARTY_LICENSES/ps2sdk.txt" \
    "THIRD_PARTY_LICENSES/gskit.txt" \
    "THIRD_PARTY_LICENSES/sdl2.txt" \
    "THIRD_PARTY_LICENSES/zlib.txt" \
    "THIRD_PARTY_LICENSES/fpattern.txt"; do
    if [[ ! -f "${DIST_DIR}/${req}" ]]; then
        fail "required file missing: ${DIST_DIR}/${req}"
    fi
done
echo -e "${GREEN}[audit] OK: required files present${NC}"

# 2. Reject commercial Fallout data and any audio/movie payload. The release
#    must never contain master.dat, critter.dat, .mve, music or sound banks.
mapfile -t OFFENDERS < <(
    find "${DIST_DIR}" -type f \( \
        -iname 'master.dat' -o \
        -iname 'critter.dat' -o \
        -iname '*.dat' -o \
        -iname '*.mve' -o \
        -iname '*.acm' -o \
        -iname '*.mus' -o \
        -iname '*.wav' -o \
        -iname '*.ogg' -o \
        -iname '*.mp3' -o \
        -iname '*.flac' -o \
        -iname '*.adp' -o \
        -iname '*.bik' -o \
        -iname '*.frm' -o \
        -iname '*.pro' -o \
        -iname '*.int' -o \
        -iname '*.msg' -o \
        -iname '*.sve' -o \
        -iname '*.sav' \
    \) -print | LC_ALL=C sort
)
if (( ${#OFFENDERS[@]} > 0 )); then
    printf '%s\n' "${OFFENDERS[@]}" >&2
    fail "commercial game data or media found in release directory"
fi
echo -e "${GREEN}[audit] OK: no DAT/MVE/audio/commercial assets${NC}"

# 3. SYSTEM.CNF must boot the USB layout documented in README_PS2.txt.
if ! grep -Fxq 'BOOT2 = mass:/FALLOUT2/FALLOUT2.ELF' "${DIST_DIR}/SYSTEM.CNF"; then
    fail "SYSTEM.CNF does not contain the mass:/FALLOUT2/FALLOUT2.ELF boot line"
fi
echo -e "${GREEN}[audit] OK: SYSTEM.CNF boots mass:/FALLOUT2/FALLOUT2.ELF${NC}"

# 4. README must describe this exact version and the v1.0.3 MVE fix.
if ! grep -Fq "Version: ${VERSION} " "${DIST_DIR}/README_PS2.txt"; then
    fail "README_PS2.txt does not declare Version: ${VERSION}"
fi
if ! grep -Fq "v${VERSION}" "${DIST_DIR}/README_PS2.txt"; then
    fail "README_PS2.txt does not mention release v${VERSION}"
fi
if ! grep -Fq "MVE" "${DIST_DIR}/README_PS2.txt"; then
    fail "README_PS2.txt does not document the MVE fix"
fi
echo -e "${GREEN}[audit] OK: README_PS2.txt documents v${VERSION} and the MVE fix${NC}"

# 5. Production ELF must be stripped and must not contain smoke harness code.
if ! file "${DIST_DIR}/FALLOUT2.ELF" | grep -q 'stripped'; then
    fail "FALLOUT2.ELF is not stripped"
fi
if grep -aEq 'SMOKE_|SUITE_|ps2_smoke' "${DIST_DIR}/FALLOUT2.ELF"; then
    fail "FALLOUT2.ELF contains smoke harness markers"
fi
echo -e "${GREEN}[audit] OK: ELF is stripped and has no smoke markers${NC}"

echo ""
echo "[audit] Release contents:"
find "${DIST_DIR}" -type f -printf '  %P  (%s bytes)\n' | LC_ALL=C sort
echo -e "${GREEN}[audit] PASS: release bundle contains no commercial assets${NC}"
