# SPDX-License-Identifier: GPL-2.0-only
# SPDX-FileCopyrightText: 2026 Baphomello

package smarterSafetyWall;

use strict;
use warnings;

use lib $Plugins::current_plugin_folder;

use Log qw(error);
use Plugins;
use SafetyWall::Plugin;
use SafetyWall::Settings;
use Skill ();

my $name = 'smarterSafetyWall';
my $folder = $Plugins::current_plugin_folder;
my $startup;
our $plugin;
my $load = sub {
	my $path = eval { SafetyWall::Settings->locate($folder) };
	if (!$path) {
		error "[$name] $@";
		return;
	}
	$plugin ||= SafetyWall::Plugin->new(name => $name);
	$plugin->load($path);
};
my $cancelStartup = sub {
	Plugins::delHook($startup) if $startup;
	undef $startup;
};
my $unload = sub {
	$cancelStartup->();
	$plugin->unload if $plugin;
	undef $plugin;
};

Plugins::register($name, 'Smarter Safety Wall manages wall placement against listed monsters',
	$unload, $cancelStartup);
# Guard handles are validated against the skill table, which loads after plugins.
if (defined Skill::lookupIDNByHandle('MG_SAFETYWALL')) {
	$load->();
} else {
	$startup = Plugins::addHook('start3', sub {
		Plugins::delHook($startup);
		undef $startup;
		$load->();
	});
}

1;
