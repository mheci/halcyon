use Mojo::Base -strict;
use testapi;
use autotest;

autotest::loadtest 'tests/01_install.pm';
autotest::loadtest 'tests/02_first_boot.pm';
autotest::loadtest 'tests/03_tasks_and_tools.pm';
autotest::loadtest 'tests/04_desktop_session.pm';

1;
