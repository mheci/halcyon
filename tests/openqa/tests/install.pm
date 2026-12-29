use Mojo::Base 'basetest';
use testapi;

sub run {
    # Give UEFI/GRUB on the installer ISO a moment to appear, then press Enter to boot Install immediately
    sleep 8;
    save_screenshot;
    send_key 'ret';

    # Wait for complete unattended Anaconda installation onto the blank 30 GiB UEFI Btrfs disk.
    # Capture periodic screenshots so live installer progress is visible in artifacts.
    my $deadline = time() + 1200;
    my $out;
    while (time() < $deadline) {
        $out = wait_serial(
            qr/HALCYON_INSTALL_FINISHED|HALCYON_INSTALL_ERROR|Install finished|UEFI Interactive Shell|Kernel panic|Emergency Mode|Failed to start Switch Root|Oops:|BUG:|Call Trace:|boot data installation failed|An unknown error has occurred|Pane is dead/,
            60
        );
        save_screenshot;
        last if defined $out;
    }

    if (!defined $out) {
        die "Timed out after 1200s waiting for Anaconda 'HALCYON_INSTALL_FINISHED' on serial0";
    }

    if ($out !~ /HALCYON_INSTALL_FINISHED|Install finished/) {
        die "Anaconda installation failed:\n$out";
    }

    record_info('Install OK', 'Complete UEFI Btrfs Anaconda installation finished cleanly.');
}

sub test_flags {
    return {fatal => 1};
}

sub post_fail_hook {
    save_screenshot;
}

1;
