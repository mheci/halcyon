#!/usr/bin/env bash
# Finalize permissions, conditional unit states, firewalld rules, and ujust symlink.
set -euox pipefail

# Ensure /efi exists on read-only composefs root so systemd-gpt-auto-generator's efi.automount succeeds
mkdir -p /efi

# Ensure helper binaries and greenboot hooks are executable
chmod 0755 \
    /usr/libexec/bees-autodetect \
    /usr/libexec/halcyon-qa-tasks \
    /usr/libexec/halcyon-update-check \
    /usr/libexec/halcyon-update-notify \
    /usr/libexec/halcyon-verify-boot \
    /usr/lib/greenboot/check/required.d/10_nvidia_kmod_check.sh \
    /usr/lib/greenboot/check/wanted.d/10_services_check.sh

# Strip spurious non-trivial POSIX ACLs from parent dirs and EFI payloads (/usr/lib/efi, /usr/lib/bootupd)
# so chunkah layers do not re-inherit default ACLs and bootupctl's `cp -rp` to FAT32 ESPs succeeds.
setfacl -k -b / /usr /usr/lib
for efi_dir in /usr/lib/efi /usr/lib/bootupd; do
    if [[ -d "${efi_dir}" ]]; then
        find "${efi_dir}" -depth -exec setfacl -k -b {} +
        if getfacl -R --skip-base "${efi_dir}" 2>/dev/null | grep -q '^# file:'; then
            echo "ERROR: ACLs still present under ${efi_dir} after setfacl -k -b" >&2
            getfacl -R --skip-base "${efi_dir}" >&2
            exit 1
        fi
    fi
done

# Provide ujust alias to blujust so both commands run Halcyon's custom recipes
if [[ ! -e /usr/bin/ujust && -x /usr/bin/blujust ]]; then
    ln -sf /usr/bin/blujust /usr/bin/ujust
fi

# Enable ydotool daemon (user unit on Fedora, fallback to system unit if packaged there)
if [[ -f /usr/lib/systemd/user/ydotool.service ]]; then
    systemctl --global enable ydotool.service || true
elif systemctl list-unit-files ydotool.service >/dev/null 2>&1; then
    systemctl enable ydotool.service || true
fi

# Enable nvidia-powerd if packaged by the NVIDIA driver stack
if systemctl list-unit-files nvidia-powerd.service >/dev/null 2>&1; then
    systemctl enable nvidia-powerd.service || true
fi

# Keep Rex network services disabled (local-only Unix socket via `ujust setup-rex-local`)
for svc in rex.service rex-login-server.service; do
    if systemctl list-unit-files "${svc}" >/dev/null 2>&1; then
        systemctl disable "${svc}" || true
    fi
done

# Allow KDE Connect through firewalld
if command -v firewall-offline-cmd >/dev/null 2>&1; then
    firewall-offline-cmd --add-service=kdeconnect || true
fi

# Ensure temporary Negativo17 repo file is absent at runtime
rm -f /etc/yum.repos.d/fedora-negativo17.repo

# Remove gamemode if pulled in transitively
if rpm --query gamemode >/dev/null 2>&1; then
    dnf5 -y remove gamemode
fi

# Refresh font cache
fc-cache -f || true
