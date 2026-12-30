#!/usr/bin/env bash
# Package Anaconda storage configuration into /images/updates.img inside a built Anaconda ISO
# (auto-loaded by anaconda-dracut without altering kernel cmdline or EFI/BIOS boot tables).
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: $0 <iso_path> [anaconda_conf_path]" >&2
    exit 1
fi

ISO_PATH="$1"
CONF_PATH="${2:-disk_config/anaconda/99-halcyon-storage.conf}"

if [[ ! -f "${ISO_PATH}" ]]; then
    echo "ERROR: ISO not found: ${ISO_PATH}" >&2
    exit 1
fi
if [[ ! -f "${CONF_PATH}" ]]; then
    echo "ERROR: Anaconda config not found: ${CONF_PATH}" >&2
    exit 1
fi

for cmd in cpio gzip implantisomd5 xorriso; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: Required tool missing: ${cmd}" >&2
        exit 1
    fi
done

ISO_DIR="$(dirname "${ISO_PATH}")"
WORK_DIR="$(mktemp -d "${ISO_DIR}/.anaconda-updates.XXXXXX")"
trap 'rm -rf "${WORK_DIR}"' EXIT

STAGE_DIR="${WORK_DIR}/rootfs"
UPDATES_IMG="${WORK_DIR}/updates.img"
TMP_ISO="${WORK_DIR}/remastered.iso"

mkdir -p "${STAGE_DIR}/etc/anaconda/conf.d"
install -m 0644 "${CONF_PATH}" "${STAGE_DIR}/etc/anaconda/conf.d/$(basename "${CONF_PATH}")"

(
    cd "${STAGE_DIR}"
    find . -mindepth 1 | LC_ALL=C sort | cpio --quiet -o -H newc --owner=0:0 | gzip -9
) > "${UPDATES_IMG}"

echo "==> Built updates.img ($(stat -c%s "${UPDATES_IMG}") bytes) containing etc/anaconda/conf.d/$(basename "${CONF_PATH}")"

xorriso \
    -indev "${ISO_PATH}" \
    -outdev "${TMP_ISO}" \
    -joliet on \
    -overwrite on \
    -map "${UPDATES_IMG}" /images/updates.img \
    -boot_image any replay

implantisomd5 --force "${TMP_ISO}"
xorriso -indev "${TMP_ISO}" -ls /images/updates.img >/dev/null
chmod 0644 "${TMP_ISO}"
mv -f "${TMP_ISO}" "${ISO_PATH}"

# Refresh any adjacent SHA-256 checksum file if present
ISO_BASE="$(basename "${ISO_PATH}")"
for sum_file in "${ISO_PATH}.sha256" "${ISO_DIR}/CHECKSUM"; do
    if [[ -f "${sum_file}" ]]; then
        (cd "${ISO_DIR}" && sha256sum "${ISO_BASE}") > "${sum_file}"
    fi
done

echo "==> Injected /images/updates.img into ${ISO_PATH} cleanly."
