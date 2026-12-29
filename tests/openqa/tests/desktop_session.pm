use Mojo::Base 'basetest';
use testapi;

sub run {
    # From the active tty3 shell, switch directly to the display manager greeter's exact VT
    my $switch_cmd = <<'END_SWITCH';
DM_VT="$(for s in $(loginctl list-sessions --no-legend | awk '{print $1}'); do if [ "$(loginctl show-session "$s" -p Class --value)" = "greeter" ]; then loginctl show-session "$s" -p VTNr --value; break; fi; done)"; printf 'halcyon\n' | sudo -S chvt "${DM_VT:-1}"
END_SWITCH
    chomp $switch_cmd;
    type_string "$switch_cmd\n";
    sleep 4;
    save_screenshot;

    # Log into the live KDE Plasma Wayland desktop as user `halcyon`
    type_string "halcyon\n";
    sleep 25;
    save_screenshot;

    # Launch kitty via KRunner (Alt+Space) to verify a real Wayland app starts inside Plasma
    send_key 'alt-space';
    sleep 3;
    type_string "kitty\n";
    sleep 6;
    save_screenshot;

    # Return to tty3 to assert Plasma Wayland processes and clean dmesg
    send_key 'ctrl-alt-f3';
    sleep 3;

    my $verify_cmd = <<'END_VERIFY';
( set -u; for _ in $(seq 1 15); do pgrep -u halcyon -x kwin_wayland >/dev/null && pgrep -u halcyon -x plasmashell >/dev/null && break; sleep 2; done; ok=1; pgrep -u halcyon -x kwin_wayland >/dev/null || { echo "FAIL: kwin_wayland not running"; ok=0; }; pgrep -u halcyon -x plasmashell >/dev/null || { echo "FAIL: plasmashell not running"; ok=0; }; pgrep -u halcyon -x kitty >/dev/null && echo "PASS: kitty running in Plasma Wayland" || echo "INFO: kitty not detected via KRunner"; printf 'halcyon\n' | sudo -S dmesg --nopager | grep -qE "Kernel panic|Oops:|BUG:|Call Trace:" && { echo "FAIL: dmesg kernel error after desktop login"; ok=0; }; if [ "$ok" -eq 1 ]; then echo "HALCYON_DESKTOP_PASS"; else echo "HALCYON_DESKTOP_FAIL"; fi ) 2>&1 | sudo tee /dev/ttyS0
END_VERIFY
    chomp $verify_cmd;
    type_string "$verify_cmd\n";

    my $out = wait_serial(qr/HALCYON_DESKTOP_PASS|HALCYON_DESKTOP_FAIL/, 60);
    save_screenshot;

    if (!defined $out) {
        die "Timed out waiting for HALCYON_DESKTOP_PASS on serial0";
    }

    if ($out !~ /HALCYON_DESKTOP_PASS/) {
        die "KDE Plasma Wayland desktop session check failed:\n$out";
    }

    record_info('Desktop OK', 'Live KDE Plasma Wayland desktop session (kwin_wayland + plasmashell) verified cleanly.');
}

sub post_fail_hook {
    save_screenshot;
}

1;
