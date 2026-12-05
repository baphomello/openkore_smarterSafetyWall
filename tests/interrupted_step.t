use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'an interrupted defensive step is replanned after healing' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall');
	$plugin->load('control/smarterSafetyWall.txt');
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };

	hook('AI_start');
	is(AI::action(), 'move', 'the confirmed replacement is selected');
	$Globals::char->{walking} = 1;
	$Globals::char->{pos_to} = { x => 5, y => 8 };
	hook('packet/character_moves', {});
	AI::dequeue();
	ok(hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 }),
		'OpenKore may still heal during the step');

	$Globals::char->{walking} = 0;
	$Globals::char->{pos_to} = { x => 5, y => 9 };
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9 });
	@Globals::ai_seq = ('skill_use');
	@Globals::ai_seq_args = ({ skillHandle => 'AL_HEAL', skill_used => 1 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the already sent Heal keeps its turn');
	AI::dequeue();
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the step is retried without waiting for the timeout');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the retry targets the confirmed wall');
	done_testing;
};

subtest 'repeated interruptions are bounded and allow combat during the pause' => sub {
	my $now = 200;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall');
	$plugin->load('control/smarterSafetyWall.txt');
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };

	for my $attempt (1 .. 2) {
		hook('AI_start');
		is(AI::action(), 'move', "attempt $attempt requests a step");
		$Globals::char->{walking} = 1;
		$Globals::char->{pos_to} = { x => 5, y => 8 };
		hook('packet/character_moves', {});
		AI::dequeue();
		$Globals::char->{walking} = 0;
		$Globals::char->{pos_to} = { x => 5, y => 9 };
		hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9 });
		$now += .2;
	}
	hook('AI_start');
	is(AI::action(), '', 'a second interruption does not cause an immediate retry loop');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'OpenKore can attack while the plugin waits to retry');
	$now += .5;
	hook('AI_start');
	is(AI::action(), 'move', 'the plugin can try again after the bounded pause');
	$Globals::char->{walking} = 1;
	$Globals::char->{pos_to} = { x => 5, y => 8 };
	hook('packet/character_moves', {});
	AI::dequeue();
	$Globals::char->{walking} = 0;
	$Globals::char->{y} = 8;
	$now += .2;
	hook('AI_start');
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0, type => 0 }) for 1 .. 10;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a subsequent spent wall starts another step');
	$Globals::char->{walking} = 1;
	$Globals::char->{pos_to} = { x => 5, y => 9 };
	hook('packet/character_moves', {});
	AI::dequeue();
	$Globals::char->{walking} = 0;
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 8 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a successful step resets the interruption backoff');
	done_testing;
};

subtest 'unrelated or unacknowledged stops do not release a step' => sub {
	my $now = 300;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall');
	$plugin->load('control/smarterSafetyWall.txt');
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	AI::dequeue();
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'a stop before the server starts the step is ignored');
	$Globals::char->{pos_to} = { x => 6, y => 8 };
	hook('packet/character_moves', {});
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'a movement to a different cell does not acknowledge the step');
	$Globals::char->{pos_to} = { x => 5, y => 8 };
	hook('packet/character_moves', {});
	hook('packet/actor_movement_interrupted', { ID => 'boss', x => 5, y => 9 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'another actor stopping does not interrupt the step');
	done_testing;
};

subtest 'stopping on the replacement counts as arrival' => sub {
	my $now = 400;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall');
	$plugin->load('control/smarterSafetyWall.txt');
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	$Globals::char->{walking} = 1;
	$Globals::char->{pos_to} = { x => 5, y => 8 };
	hook('packet/character_moves', {});
	AI::dequeue();
	$Globals::char->{walking} = 0;
	$Globals::char->{y} = 8;
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 8 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the completed step is not repeated');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'OpenKore can attack from the replacement wall');
	done_testing;
};

subtest 'packets discarded by another plugin do not alter the step' => sub {
	my $now = 500;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall');
	$plugin->load('control/smarterSafetyWall.txt');
	$Globals::spells{next} = { ID => 'next', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	AI::dequeue();
	$Globals::char->{pos_to} = { x => 5, y => 8 };
	hook('packet/character_moves', { return => 1 });
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'a discarded movement packet does not acknowledge the step');
	hook('packet/character_moves', {});
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 5, y => 9, return => 1 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'a discarded stop packet does not interrupt the step');
	done_testing;
};

done_testing;
