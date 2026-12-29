use Mojo::Base -strict;
use testapi;
use autotest;

autotest::loadtest 'tests/install.pm';
autotest::loadtest 'tests/first_boot.pm';
autotest::loadtest 'tests/tasks_and_tools.pm';
autotest::loadtest 'tests/desktop_session.pm';

1;
