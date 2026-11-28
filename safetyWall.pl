package safetyWall;

use strict;
use warnings;

use lib $Plugins::current_plugin_folder;

use Plugins;
use SafetyWall::Plugin;

my $plugin = SafetyWall::Plugin->new(
	name         => 'safetyWall',
	settingsFile => "$Plugins::current_plugin_folder/safetyWall.txt",
);

Plugins::register('safetyWall', 'Keeps a Safety Wall under the character against listed monsters', sub { $plugin->unload });
$plugin->load;

1;
