use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'stun prevents a defensive step until movement is possible' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(char => { statuses => { BODYSTATE_STUN => 1 } });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), '', 'the plugin does not queue movement while stunned');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'OpenKore retains control of its skill conditions');
	delete $Globals::char->{statuses}{BODYSTATE_STUN};
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the existing wall can be reached when the stun ends');
	done_testing;
};

subtest 'silence does not stop movement to an existing wall' => sub {
	startEncounter(char => { statuses => { HEALTHSTATE_SILENCE => 1 } });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), 'move', 'a spell restriction does not forbid an otherwise possible step');
	done_testing;
};

subtest 'an unstarted step is released when movement becomes impossible' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), 'move', 'a step is requested before the stun');
	$Globals::char->{statuses}{BODYSTATE_STUN} = 1;
	AI::dequeue();
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the step is not requeued during the stun');
	delete $Globals::char->{statuses}{BODYSTATE_STUN};
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the abandoned step can be retried immediately');
	done_testing;
};

subtest 'an interrupted wall can be retried when stun ends' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a wall is requested before the stun');
	$Globals::char->{statuses}{BODYSTATE_STUN} = 1;
	$now = 100.2;
	hook('AI_start');
	$now = 101.2;
	AI::dequeue(); # OpenKore times out the unanswered request.
	hook('AI_start');
	is(AI::action(), '', 'no new wall is requested while stunned');
	delete $Globals::char->{statuses}{BODYSTATE_STUN};
	$now = 101.4;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'protection is retried without waiting for the abandoned request');
	done_testing;
};

done_testing;
