use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

sub fight {
	my ($hits) = @_;
	startEncounter(settings => { pattern => 'around', monster_0_hits => $hits, guard => 'none' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{current} = { ID => 'current', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	return $plugin;
}

sub plannedAction {
	my ($plugin, $now) = @_;
	my $encounter = $plugin->{encounter};
	return $encounter->nextAction($encounter->state($now), $now, 1);
}

subtest 'incoming attacks invalidate a cached wall decision' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $plugin = fight(20);
	is(plannedAction($plugin, $now), undef, 'the fresh wall needs no replacement');
	for (1 .. 10) {
		$now += .2;
		hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0, type => 0 });
	}
	my $action = plannedAction($plugin, $now);
	is($action && $action->{type}, 'wall', 'attacks change the decision within the same cycle');
	$plugin->unload;
	done_testing;
};

subtest 'a confirmed wall invalidates a cached placement' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $plugin = fight(100);
	$now = 125.01;
	$plugin->{encounter}->beginCycle;
	my $action = plannedAction($plugin, $now);
	is($action && $action->{type}, 'wall', 'the halfway point allows a replacement');
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 0x7e,
		pos => { x => $action->{x}, y => $action->{y} }, lvl => 10 };
	hook('packet_areaSpell', { ID => 'replacement', sourceID => 'char', type => 0x7e });
	is(plannedAction($plugin, $now), undef, 'the confirmed replacement cancels the cached placement');
	$plugin->unload;
	done_testing;
};

done_testing;
