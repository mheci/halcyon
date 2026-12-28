#!/usr/bin/env bash
# Host-side bcvk ephemeral KVM boot gate for Halcyon OS.
set -euo pipefail

IMAGE_REF="${1:?Usage: run-bcvk-boot-test.sh <image_ref> [log_dir]}"
LOG_DIR="${2:-${PWD}/_bcvk-logs-halcyon}"

mkdir -p "${LOG_DIR}"

VIRTIOFSD_ARGS=()
VIRTIOFSD_BIN="$(command -v virtiofsd 2>/dev/null || find /usr/libexec /usr/lib -maxdepth 3 -name virtiofsd -type f 2>/dev/null | head -n 1 || true)"
if [[ -n "${VIRTIOFSD_BIN}" ]]; then
    VIRTIOFSD_ARGS=(--virtiofsd "${VIRTIOFSD_BIN}")
fi

echo "==> Running bcvk ephemeral KVM boot test for ${IMAGE_REF}..."
set +e
timeout 300 bcvk ephemeral run \
    --rm \
    --memory 4096 \
    --vcpus 2 \
    "${VIRTIOFSD_ARGS[@]}" \
    --log-dir="journal,console=${LOG_DIR}" \
    --execute="/usr/libexec/halcyon-verify-boot bcvk" \
    "${IMAGE_REF}" \
    2>&1 | tee "${LOG_DIR}/boot-check.log"
BOOT_RC="${PIPESTATUS[0]}"
set -e

echo "==> bcvk exited with status ${BOOT_RC}"

if [[ -f "${LOG_DIR}/console.txt" ]]; then
    echo "==> VM serial console log tail (last 120 lines):"
    tail -n 120 "${LOG_DIR}/console.txt" || true
    if grep -qE 'Kernel panic|Emergency Mode|Failed to start Switch Root|Oops:|BUG:|Call Trace:' "${LOG_DIR}/console.txt"; then
        echo "ERROR: Fatal boot error detected in VM serial console log!" >&2
        BOOT_RC=1
    fi
else
    echo "WARN: ${LOG_DIR}/console.txt was not produced by bcvk." >&2
fi

if [[ "${BOOT_RC}" -ne 0 ]]; then
    echo "ERROR: bcvk KVM boot test failed for ${IMAGE_REF} (exit=${BOOT_RC})" >&2
    exit "${BOOT_RC}"
fi

if ! grep -q 'HALCYON_SMOKE_PASS' "${LOG_DIR}/boot-check.log"; then
    echo "ERROR: HALCYON_SMOKE_PASS marker missing from boot-check.log!" >&2
    exit 1
fi

echo "==> bcvk KVM boot test passed for ${IMAGE_REF}!"
