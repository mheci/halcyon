use Mojo::Base 'basetest';
use testapi;

sub run {
    # Switch to tty3 virtual console and log in as the newly installed `halcyon` user
    send_key 'ctrl-alt-f3';
    sleep 4;
    save_screenshot;

    type_string "halcyon\n";
    sleep 3;
    type_string "halcyon\n";
    sleep 4;
    save_screenshot;

    # Cache sudo credential once for privileged checks inside halcyon-qa-tasks, then stream full output to serial0
    type_string "printf 'halcyon\\n' | sudo -S -v && /usr/libexec/halcyon-qa-tasks 2>&1 | sudo tee /dev/ttyS0\n";

    my $out = wait_serial(qr/HALCYON_TASKS_PASS|HALCYON_TASKS_FAIL/, 300);
    save_screenshot;

    if (!defined $out) {
        die "Timed out after 300s waiting for HALCYON_TASKS_PASS on serial0";
    }

    if ($out !~ /HALCYON_TASKS_PASS/) {
        die "Post-install multi-task verification failed:\n$out";
    }

    record_info('Tasks OK', 'All post-install system, update, ujust, compiler, runtime, container, and app tasks passed.');
}

sub test_flags {
    return {fatal => 1};
}

sub post_fail_hook {
    save_screenshot;
}

1;
