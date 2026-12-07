use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'a configured minimum protects the first long cast' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', monster_0_hits => 100, guard => 'WZ_STORMGUST',
		skillLock_0 => 'WZ_STORMGUST', skillLock_0_seconds => 12 });
	$Globals::config{attackSkillSlot_0} = 'WZ_STORMGUST';
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	$now = 137;
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'a wall with insufficient lifetime cannot authorize the configured long cast');
	$plugin->{encounter}->confirmLock('WZ_STORMGUST', 16);
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 16, 'a longer confirmed lock takes precedence');
	done_testing;
};

subtest 'OpenKore minimum cast time contributes to coverage' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', monster_0_hits => 100, guard => 'WZ_STORMGUST' });
	$Globals::config{attackSkillSlot_0} = 'WZ_STORMGUST';
	$Globals::config{attackSkillSlot_0_minCastTime} = 12;
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	$now = 137;
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'the configured OpenKore wait cannot be ignored');
	done_testing;
};

subtest 'a configured short lock replaces the unknown default' => sub {
	startEncounter(settings => { skillLock_0 => 'WZ_STORMGUST', skillLock_0_seconds => 1.5 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 1.5, 'the user-provided value replaces the four-second fallback');
	$plugin->{encounter}->confirmLock('WZ_STORMGUST', 2);
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 2, 'a longer server-confirmed cast increases the reservation');
	$SafetyWallTest::OpenKore::settings{skillLock_0_seconds} = 3;
	$plugin->load;
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 3, 'reload applies the new minimum');
	delete @SafetyWallTest::OpenKore::settings{qw(skillLock_0 skillLock_0_seconds)};
	$plugin->load;
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 2, 'removing the minimum preserves the server observation');
	done_testing;
};

done_testing;
