use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

sub fight {
	my (%settings) = @_;
	startEncounter(settings => { pattern => 'around', monster_0_hits => 20, %settings });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	return $plugin;
}

subtest 'zero damage from Fire Bolt does not spend the wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $plugin = fight();
	hook('packet/skill_use', { sourceID => 'boss', targetID => 'char', skillID => 19, damage => 0 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the magic hit does not cause a defensive step');
	done_testing;
};

subtest 'unknown skills remain conservative and the list is configurable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	for my $case (
		[5, {}, 'move', 'an unknown skill may have depleted the wall'],
		[19, { bypassSkills => 'none' }, 'move', 'a server can disable the default classification'],
		[89, { bypassSkills => 'WZ_STORMGUST' }, '', 'a server can identify another bypass skill'],
	) {
		my $plugin = fight(%{ $case->[1] });
		hook('packet/skill_use', { sourceID => 'boss', targetID => 'char', skillID => $case->[0], damage => 0 });
		$now += .2;
		hook('AI_start');
		is(AI::action(), $case->[2], $case->[3]);
		$now += 1;
	}
	done_testing;
};

done_testing;
