# Halcyon OS

[![Build Halcyon OS](https://github.com/mheci/halcyon/actions/workflows/build.yml/badge.svg)](https://github.com/mheci/halcyon/actions/workflows/build.yml)
[![Smoke-boot qcow2 in openQA (isotovideo)](https://github.com/mheci/halcyon/actions/workflows/smoke-boot.yml/badge.svg)](https://github.com/mheci/halcyon/actions/workflows/smoke-boot.yml)
[![Cleanup old GHCR images](https://github.com/mheci/halcyon/actions/workflows/clean.yml/badge.svg)](https://github.com/mheci/halcyon/actions/workflows/clean.yml)

Custom [BlueBuild](https://blue-build.org/) desktop OS image (`ghcr.io/mheci/halcyon:latest`) built strictly with official BlueBuild v1 modules on top of `ghcr.io/blue-build/base-images/fedora-kinoite-nvidia-open:latest` (Fedora 45, KDE Plasma, stock kernel + signed NVIDIA Open drivers).

## Stack

- **Base & GPU:** `ghcr.io/blue-build/base-images/fedora-kinoite-nvidia-open:latest`, Negativo17 `fedora-multimedia` Mesa & codecs, VA-API NVIDIA hardware decode, HDR/VRR env vars, 100 GiB NVIDIA/Mesa shader caches, `lact`, `scx-scheds`/`scx-tools` (`scx_loader` defaulting to `scx_lavd`), low-latency & `zswap` `kargs` (`processor.max_cstate=1`, `nvme_core.default_ps_max_latency_us=0`, `zswap.enabled=1`, `zswap.max_pool_percent=20`, `zswap.shrinker_enabled=1`, with `zstd` compressor configured before `swap.target`)
- **Reliability, Storage & Updates:** `ext4` default root filesystem (`/usr/lib/bootc/install/50-halcyon.toml`, with installer Automatic partitioning configured for `ext4` + swap partition and `Btrfs` available in Custom), `earlyoom` + `zstd` `zswap` backed by a disk swap partition (`zram0` and `systemd-oomd` disabled), `greenboot` offline-safe boot health & NVIDIA kmod rollback check, and **notify-only updates** (all auto-download timers masked; weekly check-only `bootc upgrade --check` KDE desktop notification; run `ujust up` to upgrade everything including the OS)
- **Gaming & Capture:** `steam`, `steam-devices`, `heroic-games-launcher`, `faugus-launcher`, `terra-gamescope` (+ `i686`/`x86_64` libs), `terra-mangohud` (`i686`/`x86_64`), `ScopeBuddy`, `protonplus`, `obs-studio` + `obs-vkcapture`, `SCSKiller` (SHA-256 verified AppImage), no `gamemode`
- **Desktop, Browsers & Fonts:** `zen-browser`, `brave-origin`, `BrowserOS` (Firefox removed), `kitty`, `keepassxc`, `mpv`, `lollypop`, `kde-connect`, `blender`, `kdevelop`, full GStreamer codecs & KDE thumbnailers, Nerd Fonts via BlueBuild `fonts` module, zero preinstalled Flatpaks
- **Dev, Android, Wayland, KVM & AI:** `bun`, `deno`, `nodejs`/`npm`, `uv`, `mise`, `starship`, `unityhub`, `.NET 10 SDK`, `android-studio`, `android-tools`, `scrcpy`, OpenJDK 25, C/C++/Rust/Iced/Flutter & Wayland `-devel`/utils (`wayland-utils`, `wayland-protocols-devel`, `wtype`, `wev`, `wlr-randr`, `qt6-qtwayland-devel`), `podman-docker` + `podman.socket`, KVM/libvirt/`virt-manager`/`edk2-ovmf`/`swtpm`, `OpenCode Desktop`, `T3 Code Desktop`, `XERJ`, local-only `Rex` + `Rex Rune`, and custom `ujust` recipes (`files/justfiles/halcyon.just`)

## Install & Usage

### Switch from an existing Fedora Atomic / bootc system
```bash
sudo bootc switch ghcr.io/mheci/halcyon:latest
systemctl reboot
```

### First-boot user setup & full-system upgrades
```bash
# Provision user-layer AI tools, mise runtimes, Superwhisper, Android SDK, Rex local server, and groups:
ujust setup-all

# Upgrade everything (Halcyon OS via bootc, Flatpaks if any, mise, Claude Code, Superwhisper):
ujust up

# Run diagnostics:
ujust doctor
```

### Verify image signature
```bash
cosign verify --new-bundle-format=false --key cosign.pub ghcr.io/mheci/halcyon:latest
```

## Autonomous CI

- **Daily Build, Sign & KVM Boot Gate (`build.yml`):** Builds `ghcr.io/mheci/halcyon:latest` daily at 06:00 UTC (and on `main` pushes/PRs) via `blue-build/github-action` with `chunkah` rechunking and Cosign signing, then verifies signature, static image contents (including zero EFI POSIX ACLs and zero preinstalled Flatpaks), and ephemeral `bcvk` KVM boot.
- **Daily Full-Install & Multi-Task openQA Suite (`smoke-boot.yml`):** Builds an unattended UEFI `ext4` `anaconda-iso` with injected `99-halcyon-storage.conf` daily at 06:45 UTC (or on `workflow_dispatch`), boots it in standalone openQA `isotovideo` onto a blank 60 GiB UEFI disk, runs a complete Anaconda Automatic installation (`install.pm`, creating `ext4` `/` + disk swap partition), reboots into the installed system (`first_boot.pm`), executes post-install system/swap/`zswap`/update/`ujust`/compiler/runtime/container/app/font tasks (`tasks_and_tools.pm`), and logs into a live KDE Plasma Wayland desktop (`desktop_session.pm`), archiving screenshots, video, and serial logs.
