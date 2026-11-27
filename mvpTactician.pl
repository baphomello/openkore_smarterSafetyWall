package mvpTactician;

use strict;
use warnings;

use lib $Plugins::current_plugin_folder;

use Plugins;
use MvpTactician::Plugin;

my $plugin = MvpTactician::Plugin->new(
	name    => 'mvpTactician',
	version => '0.1.0',
);

Plugins::register('mvpTactician', 'Safe MVP casting tactics for Wizard classes', sub { $plugin->unload });
$plugin->load;

1;
