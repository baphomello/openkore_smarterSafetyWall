use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'a completed long cast is learned' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 12000 });
	hook('AI_start');
	$now = 112;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89 });
	hook('AI_start');
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 12,
		'a server-confirmed cast longer than ten seconds informs future protection');
	done_testing;
};

subtest 'a delayed completion can confirm a long cast after the estimated end' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 12000 });
	hook('AI_start');
	$now = 112.1;
	hook('AI_start');
	is(AI::action(), '', 'the announced cast is not preempted while completion is briefly delayed');
	$now = 112.2;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89 });
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a matching completion releases the next action');
	cmp_ok($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), '>=', 12.19,
		'the delayed matching completion still supplies its observed duration');
	done_testing;
};

subtest 'a cancelled cast is not learned as a complete skill lock' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 4000 });
	$now += .2;
	hook('AI_start');
	$now += .5;
	hook('packet_castCancelled', { sourceID => 'char' });
	$now += .2;
	hook('AI_start');
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 4, 'the default remains until a cast completes');
	done_testing;
};

subtest 'a failed cast preserves earlier complete observations' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	my $encounter = $plugin->{encounter};
	$encounter->sampleLock('WZ_STORMGUST', 95);
	$encounter->sampleLock(undef, 97);
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 4000 });
	$now += .2;
	hook('AI_start');
	$now += .5;
	hook('packet_skillfail', { skillID => 89, cause => 0 });
	$now += .2;
	hook('AI_start');
	is($encounter->lockSeconds('WZ_STORMGUST'), 2, 'the earlier complete sample is retained');
	done_testing;
};

subtest 'unrelated failures and cancellations leave the current sample intact' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 4000 });
	$now += 1;
	hook('AI_start');
	$now += .2;
	hook('packet_castCancelled', { sourceID => 'boss' });
	hook('packet_skillfail', { skillID => 86, cause => 0 });
	$now = 103;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89 });
	hook('AI_start');
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 3, 'the completed cast uses the server announcement time');
	done_testing;
};

done_testing;
