use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

for my $case (
	[undef, 'packet_areaSpell', 'a level-less wall reported on its own'],
	[10, 'packet/area_spell_multiple3', 'a wall included in a batched ground packet'],
) {
	subtest $case->[2] => sub {
		my ($now, $mode) = (100, 2);
		no warnings 'redefine';
		local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
			local *SafetyWall::Kore::SkillEvents::time = sub { $now };
		local *AI::state = sub { $mode };
		startEncounter();
		my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
		$plugin->load;
		hook('AI_start', { state => $mode });
		hook('packet/skill_cast', { sourceID => 'char', targetID => "\0" x 4,
			skillID => 12, x => 5, y => 9, wait => 500 });
		$mode = 0;
		hook('AI_start', { state => $mode });
		$now = 100.6;
		hook('packet_skilluse', { sourceID => 'char', targetID => '', skillID => 12 });
		$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
			pos => { x => 5, y => 9 }, defined $case->[0] ? (lvl => $case->[0]) : () };
		hook($case->[1], { ID => 'wall', sourceID => 'char', type => 0x7e, x => 5, y => 9 });
		$now = 142;
		$mode = AI::AUTO;
		hook('AI_start', { state => $mode });
		my $state = $plugin->{encounter}->state($now);
		is($state->{walls}[0]{level}, 10, 'the wall keeps its reported or requested level');
		cmp_ok($state->{walls}[0]{age}, '>=', 41, 'its age starts at the server observation');
		cmp_ok($state->{placementSeconds}, '<', 1, 'confirmation timing excludes the paused interval');
		ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
			'the guard does not treat the old wall as fresh');
		$plugin->unload;
		done_testing;
	};
}

done_testing;
