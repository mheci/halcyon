use Mojo::Base 'basetest';
use testapi;

sub run {
    # Run live KDE Plasma Wayland login + kitty launch check from tty3 and stream output to serial0.
    # Restarting display-manager with a temporary autologin drop-in switches QEMU's active VT to
    # the live Plasma Wayland desktop so save_screenshot captures the desktop with kitty open.
    my $script = <<'END_SCRIPT';
printf 'halcyon\n' | sudo -S -v
cat <<'EOS' > /tmp/qa-desktop.sh
#!/usr/bin/env bash
set -uo pipefail
S="$(basename "$(ls /usr/share/wayland-sessions/plasma*.desktop 2>/dev/null | head -n 1)" 2>/dev/null || echo plasma.desktop)"
sudo mkdir -p /etc/plasmalogin.conf.d
printf '[Autologin]\nUser=halcyon\nSession=%s\n' "$S" | sudo tee /etc/plasmalogin.conf.d/99-qa.conf >/dev/null
sudo systemctl restart display-manager.service
for _ in $(seq 1 30); do
  pgrep -u halcyon -x kwin_wayland >/dev/null && pgrep -u halcyon -x plasmashell >/dev/null && break
  sleep 2
done
sudo rm -f /etc/plasmalogin.conf.d/99-qa.conf
ok=1
pgrep -u halcyon -x kwin_wayland >/dev/null && echo "PASS: kwin_wayland" || { echo "FAIL: kwin_wayland"; ok=0; }
pgrep -u halcyon -x plasmashell >/dev/null && echo "PASS: plasmashell" || { echo "FAIL: plasmashell"; ok=0; }
U="$(id -u halcyon)"
W="$(find "/run/user/$U" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' 2>/dev/null | head -n 1 || true)"
if [[ -n "$W" && "$ok" -eq 1 ]]; then
  nohup env XDG_RUNTIME_DIR="/run/user/$U" WAYLAND_DISPLAY="$W" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$U/bus" kitty --title "Halcyon QA" sh -c 'sleep 30' >/tmp/kitty.log 2>&1 &
  sleep 5
  pgrep -u halcyon -x kitty >/dev/null && echo "PASS: kitty on $W" || { echo "FAIL: kitty on $W"; cat /tmp/kitty.log; ok=0; }
else
  echo "FAIL: no wayland socket in /run/user/$U"; ok=0
fi
if sudo dmesg --nopager | grep -qE 'Kernel panic|Oops:|BUG:|Call Trace:|general protection fault'; then
  echo "FAIL: dmesg kernel error"; ok=0
else
  echo "PASS: clean dmesg"
fi
if [[ "$ok" -eq 1 ]]; then echo "HALCYON_DESKTOP_PASS"; exit 0; fi
loginctl list-sessions --no-pager || true
sudo journalctl -u display-manager.service -n 30 --no-pager || true
echo "HALCYON_DESKTOP_FAIL"; exit 1
EOS
bash /tmp/qa-desktop.sh 2>&1 | sudo tee /dev/ttyS0
END_SCRIPT

    type_string "$script";

    my $out = wait_serial(qr/HALCYON_DESKTOP_PASS|HALCYON_DESKTOP_FAIL/, 180);
    save_screenshot;

    if (!defined $out) {
        die "Timed out waiting for HALCYON_DESKTOP_PASS on serial0";
    }

    if ($out !~ /HALCYON_DESKTOP_PASS/) {
        die "KDE Plasma Wayland desktop session check failed:\n$out";
    }

    record_info('Desktop OK', 'Live KDE Plasma Wayland desktop session (kwin_wayland + plasmashell + kitty) verified cleanly.');
}

sub post_fail_hook {
    save_screenshot;
}

1;
