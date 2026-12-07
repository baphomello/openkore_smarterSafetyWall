use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'a muted character cannot request a wall' => sub {
	my $now = 100;
	my $attempts = 0;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::ai_skillUse = sub { ++$attempts; return };
	my $boss = startEncounter(char => { muted => 1 }, monster => { dmgToYou => 0 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	is($attempts, 0, 'a muted cast is not attempted');
	is(AI::action(), '', 'no wall task is requested');
	ok(hook('checkMonsterAutoAttack', { monster => $boss, return => 1 }), 'OpenKore can select the target');
	done_testing;
};

subtest 'an unqueued cast releases combat and retries later' => sub {
	my $now = 100;
	my $reject = 1;
	my $queue = AI->can('ai_skillUse');
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::ai_skillUse = sub { return if $reject; return $queue->(@_) };
	my $boss = startEncounter(monster => { dmgToYou => 0 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	is(AI::action(), '', 'the rejected action is not in the queue');
	my $state = $plugin->{encounter}->state($now);
	is($plugin->{encounter}->pendingAction($state, $now), undef, 'no phantom wall remains pending');
	ok(hook('checkMonsterAutoAttack', { monster => $boss, return => 1 }), 'the target can be selected during backoff');
	$reject = 0;
	$now += 3.1;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the wall can be retried after OpenKore accepts actions again');
	done_testing;
};

subtest 'an old queued wall does not confirm a new request' => sub {
	my $queue = AI->can('ai_skillUse');
	my $reject = 1;
	no warnings 'redefine';
	local *AI::ai_skillUse = sub { return if $reject; return $queue->(@_) };
	startEncounter();
	@Globals::ai_seq = ('skill_use');
	@Globals::ai_seq_args = ({ skillHandle => 'MG_SAFETYWALL', x => 5, y => 9 });
	my $kore = SafetyWall::Kore->new;
	ok(!$kore->castWall(10, { x => 5, y => 9 }), 'only a newly enqueued task confirms the request');
	$reject = 0;
	ok($kore->castWall(10, { x => 5, y => 9 }), 'a new matching task is recognized');
	done_testing;
};

done_testing;
