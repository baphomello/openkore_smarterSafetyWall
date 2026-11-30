package smarterSafetyWall;

use strict;
use warnings;

use lib $Plugins::current_plugin_folder;

use Plugins;
use SafetyWall::Plugin;

my $name = 'smarterSafetyWall';
my $plugin = SafetyWall::Plugin->new(
	name         => $name,
	settingsFile => "$Plugins::current_plugin_folder/$name.txt",
);

Plugins::register($name, 'Smarter Safety Wall manages wall placement against listed monsters', sub { $plugin->unload });
$plugin->load;

1;
