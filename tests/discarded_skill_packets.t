use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'a discarded cast announcement creates no lock' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89,
		wait => 12000, return => 1 });
	is($plugin->{kore}->lockingSkill, undef, 'a packet rejected by another plugin is ignored');
	hook('AI_start');
	is(AI::action(), 'skill_use', 'defense can proceed without a phantom cast');
	done_testing;
};

subtest 'discarded incoming damage does not spend the wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', monster_0_hits => 20 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	for my $wall ([current => 5, 9], [replacement => 5, 8]) {
		$Globals::spells{$wall->[0]} = { ID => $wall->[0], sourceID => 'char', type => 0x7e,
			pos => { x => $wall->[1], y => $wall->[2] }, lvl => 10 };
	}
	hook('AI_start');
	hook('packet/skill_use', { sourceID => 'boss', targetID => 'char', skillID => 5,
		damage => 0, return => 1 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the ignored hit does not trigger a defensive step');
	done_testing;
};

subtest 'discarded Water Ball damage does not extend a volley' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 86, wait => 100 });
	$now = 100.1;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 86 });
	$now = 100.5;
	hook('packet/skill_use', { sourceID => 'char', targetID => 'boss', skillID => 86,
		src_speed => 1000, damage => 1, return => 1 });
	is($plugin->{kore}->lockingSkill, undef, 'a rejected damage packet does not extend the volley');
	done_testing;
};

done_testing;
