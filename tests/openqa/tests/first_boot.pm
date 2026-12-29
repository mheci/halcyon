use Mojo::Base 'basetest';
use testapi;

sub run {
    # After `reboot --eject`, QEMU boots straight from the freshly installed UEFI Btrfs disk.
    # Wait for halcyon-smoke-boot.service to verify kernel, dmesg, core daemons, greenboot, and display manager.
    my $out = wait_serial(
        qr/HALCYON_SMOKE_PASS|HALCYON_SMOKE_FAIL|Kernel panic|Emergency Mode|Failed to start Switch Root|Oops:|BUG:|Call Trace:|bad shim signature|Failed to boot both default and fallback entries/,
        360
    );

    # Capture screenshot of the live graphical display manager (SDDM / Plasma Login Manager)
    save_screenshot;

    if (!defined $out) {
        die "Timed out after 360s waiting for HALCYON_SMOKE_PASS on serial0";
    }

    if ($out !~ /HALCYON_SMOKE_PASS/) {
        die "First boot detected fatal error on serial0:\n$out";
    }

    record_info('First Boot OK', 'Installed UEFI Btrfs system booted cleanly with active display manager.');
}

sub test_flags {
    return {fatal => 1};
}

sub post_fail_hook {
    save_screenshot;
}

1;
