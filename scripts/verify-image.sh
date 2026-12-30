#!/usr/bin/env bash
# Static in-container verification for built Halcyon OS OCI images.
set -euo pipefail

EXPECTED_BINARIES=(
    scx_lavd
    scxctl
    earlyoom
    lact
    scopebuddy
    scb
    scskiller
    browseros
    t3code
    opencode-desktop
    nvidia-smi
    steam
    gamescope
    mangohud
    obs
    lollypop
    keepassxc
    kdevelop
    wayland-info
    wtype
    wev
    wlr-randr
    bun
    node
    npm
    npx
    deno
    uv
    uvx
    fastfetch
    curl
    aria2c
    mpv
    wl-copy
    jq
    yq
    ydotool
    bat
    eza
    fzf
    zoxide
    btop
    shellcheck
    hyperfine
    xerj
    mise
    starship
    rex
    rex-rune
    fcitx5
    kitty
    flatpak
    android-studio
    blender
    dotnet
    javac
    ujust
    blujust
)

EXPECTED_RPMS=(
    scx-scheds
    scx-tools
    lact
    terra-gamescope
    terra-gamescope-libs
    terra-mangohud
    earlyoom
    greenboot
    greenboot-default-health-checks
    obs-studio-plugin-vkcapture
    lollypop
    keepassxc
    kdevelop
    wayland-utils
    wayland-protocols-devel
    wtype
    wev
    wlr-randr
    qt6-qtwayland-devel
    zen-browser
    brave-origin
    unityhub
    faugus-launcher
    heroic-games-launcher
    kde-connect
)

EXPECTED_APP_DIRS=(
    /usr/lib/halcyon/apps/scskiller
    /usr/lib/halcyon/apps/browseros
    /usr/lib/halcyon/apps/t3code
)

EXPECTED_ENABLED_UNITS=(
    earlyoom.service
    greenboot-healthcheck.service
    greenboot-set-rollback-trigger.service
    scx_loader.service
    lactd.service
    libvirtd.service
    podman.socket
    halcyon-update-check.timer
    halcyon-smoke-boot.service
    halcyon-zswap-compressor.service
)

EXPECTED_MASKED_OR_DISABLED_UNITS=(
    systemd-oomd.service
    bootc-fetch-apply-updates.timer
    rpm-ostreed-automatic.timer
    flatpak-system-updates.timer
)

EXPECTED_CONFIGS=(
    /etc/default/earlyoom
    /etc/greenboot/greenboot.conf
    /etc/systemd/zram-generator.conf
    /etc/modules-load.d/zswap.conf
    /etc/environment.d/90-gpu-dev.conf
    /etc/scx_loader/config.toml
    /etc/sysctl.d/99-desktop-tuning.conf
    /usr/share/halcyon/core-daemons.list
    /usr/libexec/halcyon-qa-tasks
    /usr/libexec/halcyon-update-check
    /usr/libexec/halcyon-update-notify
    /usr/libexec/halcyon-verify-boot
    /usr/lib/bootc/install/50-halcyon.toml
    /usr/share/bluebuild/justfiles/halcyon.just
    /usr/share/applications/browseros.desktop
    /usr/share/applications/t3code.desktop
    /usr/share/applications/scskiller.desktop
    /usr/share/applications/godot.desktop
)

echo "==> Verifying core binaries..."
for bin in "${EXPECTED_BINARIES[@]}"; do
    command -v "${bin}" >/dev/null || {
        echo "MISSING BINARY: ${bin}" >&2
        exit 1
    }
done

echo "==> Verifying key RPMs..."
for pkg in "${EXPECTED_RPMS[@]}"; do
    rpm -q "${pkg}" >/dev/null || {
        echo "MISSING RPM: ${pkg}" >&2
        exit 1
    }
done

echo "==> Verifying removed RPMs are absent..."
for pkg in firefox gamemode; do
    if rpm -q "${pkg}" >/dev/null 2>&1; then
        echo "UNEXPECTED RPM PRESENT: ${pkg}" >&2
        exit 1
    fi
done

echo "==> Verifying immutable extracted app directories..."
for app_dir in "${EXPECTED_APP_DIRS[@]}"; do
    test -d "${app_dir}" || {
        echo "MISSING APP DIR: ${app_dir}" >&2
        exit 1
    }
done

echo "==> Verifying greenboot-rs binary and health checks..."
test -x /usr/libexec/greenboot/greenboot || {
    echo "MISSING greenboot-rs binary" >&2
    exit 1
}
bash -n /usr/lib/greenboot/check/required.d/*.sh /usr/lib/greenboot/check/wanted.d/*.sh
/usr/lib/greenboot/check/required.d/10_nvidia_kmod_check.sh || {
    echo "WARN: 10_nvidia_kmod_check.sh exited non-zero (expected only if runner exposes NVIDIA PCI without loaded module)" >&2
}

echo "==> Verifying enabled systemd units..."
for unit in "${EXPECTED_ENABLED_UNITS[@]}"; do
    systemctl is-enabled "${unit}" >/dev/null || {
        echo "UNIT NOT ENABLED: ${unit}" >&2
        exit 1
    }
done

echo "==> Verifying masked/disabled systemd units..."
for unit in "${EXPECTED_MASKED_OR_DISABLED_UNITS[@]}"; do
    if systemctl is-enabled "${unit}" 2>/dev/null | grep -qx enabled; then
        echo "ERROR: ${unit} should be disabled or masked" >&2
        exit 1
    fi
done

echo "==> Verifying system config files..."
for cfg in "${EXPECTED_CONFIGS[@]}"; do
    test -f "${cfg}" || {
        echo "MISSING CONFIG: ${cfg}" >&2
        exit 1
    }
done

echo "==> Verifying default bootc root filesystem config (ext4)..."
if ! grep -Eq '^[[:space:]]*type[[:space:]]*=[[:space:]]*"ext4"[[:space:]]*$' /usr/lib/bootc/install/50-halcyon.toml; then
    echo "ERROR: /usr/lib/bootc/install/50-halcyon.toml does not set type = \"ext4\"" >&2
    exit 1
fi

echo "==> Verifying zram-generator is disabled (swap partition + zswap used instead)..."
if grep -Eq '^[[:space:]]*\[zram' /etc/systemd/zram-generator.conf; then
    echo "ERROR: /etc/systemd/zram-generator.conf still defines a [zram*] device" >&2
    exit 1
fi

echo "==> Verifying zero preinstalled Flatpaks..."
if [[ -d /var/lib/flatpak/app ]] && [[ -n "$(ls -A /var/lib/flatpak/app 2>/dev/null)" ]]; then
    echo "ERROR: Expected zero preinstalled Flatpaks in /var/lib/flatpak/app" >&2
    exit 1
fi

echo "==> Verifying EFI payloads have no non-trivial POSIX ACLs (prevents bootupctl FAT32 EOPNOTSUPP)..."
for efi_dir in /usr/lib/efi /usr/lib/bootupd; do
    if [[ -d "${efi_dir}" ]] && command -v getfacl >/dev/null 2>&1; then
        if getfacl -R --skip-base "${efi_dir}" 2>/dev/null | grep -q '^# file:'; then
            echo "ERROR: Non-trivial POSIX ACLs found under ${efi_dir}:" >&2
            getfacl -R --skip-base "${efi_dir}" >&2
            exit 1
        fi
    fi
done

echo "==> Halcyon OS image verification passed!"
