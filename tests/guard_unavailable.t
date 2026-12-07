use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

sub fight {
	my ($now, $gems) = @_;
	startEncounter(settings => { pattern => 'around', monster_0_hits => 100, guard => 'WZ_STORMGUST' },
		char => { gems => defined $gems ? $gems : 5 });
	$Globals::config{attackSkillSlot_0} = 'WZ_STORMGUST';
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{current} = { ID => 'current', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	$$now = 142;
	hook('AI_start');
	return $plugin;
}

sub allowed { return hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }) }

subtest 'a guarded attack is released without a replacement or resources' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = sub { $now };
	my $plugin = fight(\$now, 0);
	ok(allowed(), 'OpenKore can attack while no new wall can be made');
	$plugin->unload;
	done_testing;
};

subtest 'a guarded attack is released when no replacement cell exists' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = sub { $now };
	local *SafetyWallTest::Field::isWalkable = sub { $_[1] == 5 && $_[2] == 9 };
	my $plugin = fight(\$now);
	ok(allowed(), 'resources alone do not make a blocked replacement feasible');
	$plugin->unload;
	done_testing;
};

subtest 'a confirmed suitable replacement still defers the attack' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = sub { $now };
	my $plugin = fight(\$now, 0);
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('packet_areaSpell', { ID => 'replacement', sourceID => 'char', type => 0x7e });
	ok(!allowed(), 'the attack can wait for a viable confirmed replacement');
	$plugin->unload;
	done_testing;
};

subtest 'checking whether a replacement exists does not rank every water cell' => sub {
	my $now = 100;
	my $waterChecks = 0;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { ++$waterChecks; return 1 };
	startEncounter(settings => { pattern => 'around', monster_0_hits => 100, monster_0_preferWater => 1,
		guard => 'WZ_STORMGUST', skillLock_0 => 'WZ_STORMGUST', skillLock_0_seconds => 46 });
	$Globals::config{attackSkillSlot_0} = 'WZ_STORMGUST';
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{current} = { ID => 'current', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	$waterChecks = 0;
	ok(!allowed(), 'a feasible replacement keeps the guarded skill waiting');
	cmp_ok($waterChecks, '<', 100, 'the feasibility check stops without ranking the full water area');
	$plugin->unload;
	done_testing;
};

done_testing;
