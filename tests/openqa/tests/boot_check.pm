use Mojo::Base 'basetest';
use testapi;

sub run {
    # Wait for UEFI + kernel + systemd + halcyon-smoke-boot.service to report pass/fail on serial0
    my $out = wait_serial(
        qr/HALCYON_SMOKE_PASS|HALCYON_SMOKE_FAIL|Kernel panic|Emergency Mode|Failed to start Switch Root|Oops:|BUG:|Call Trace:|bad shim signature|Failed to boot both default and fallback entries/,
        300
    );

    # Capture screenshot of the live graphical display (SDDM / error screen) on both pass and fail
    save_screenshot;

    if (!defined $out) {
        die "Timed out after 300s waiting for HALCYON_SMOKE_PASS on serial0";
    }

    if ($out =~ /Kernel panic|Emergency Mode|Failed to start Switch Root|Oops:|BUG:|Call Trace:|bad shim signature|Failed to boot both default and fallback entries|HALCYON_SMOKE_FAIL/) {
        die "Smoke-boot detected fatal boot error on serial0:\n$out";
    }

    record_info('Boot OK', 'Kernel, systemd, greenboot, and display manager verified cleanly.');
}

sub post_fail_hook {
    save_screenshot;
}

1;
