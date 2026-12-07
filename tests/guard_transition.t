use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWallTest::Guard qw(wallFight);

subtest 'a burst at the start of combat is reflected in coverage' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', monster_0_hits => 16 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	for my $time (100, 100.25, 100.5, 100.75) {
		$now = $time;
		hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 });
	}
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'the observed burst prevents a long cast that the remaining wall cannot cover');
	done_testing;
};

subtest 'a blocked attack can use a confirmed replacement sooner' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'the current wall does not cover the attack');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the character steps before the current wall is spent');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the destination is the confirmed replacement');
	done_testing;
};

subtest 'a later available attack cancels a stale rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .05;
	hook('AI_start');
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 }),
		'another attack remains available');
	$Globals::ai_seq_args[0]{attackMethod}{type} = 'skill';
	hook('AI::Attack::main', { target => $boss });
	$now += .15;
	hook('AI_start');
	is(AI::action(), 'attack', 'the old denial does not interrupt the available attack');
	done_testing;
};

subtest 'a normal attack is allowed to continue' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('packet_pre/sendAttack', { monID => 'boss', flag => 7 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'a sent weapon attack is not interrupted by the rejected skill');
	done_testing;
};

subtest 'a matching available alternative prevents an early step' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	$Globals::config{attackSkillSlot_1_monsters} = '3975';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the alternative remains available for this monster');
	done_testing;
};

subtest 'ordinary attacks skip early rotation eligibility checks' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 });
	local *SafetyWall::Kore::attackSlotEligible = sub { die "unexpected eligibility check\n" };
	my $ok = eval { hook('AI::Attack::main', { target => $boss }); 1 };
	ok($ok, 'no guard denial means no target eligibility evaluation');
	diag $@ unless $ok;
	done_testing;
};

subtest 'a skill on cooldown does not trigger an early rotation' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	local *Misc::skillOnCooldown = sub { 1 };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'a cooldown alone does not spend the replacement early');
	done_testing;
};

subtest 'a replacement must also cover the guarded attack' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0,
		type => Network::PacketParser::ACTION_ATTACK_LUCKY() }) for 1 .. 9;
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'pressure blocks the attack');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the plugin stays when the fresh wall is insufficient too');
	done_testing;
};

subtest 'an unreachable replacement is not selected for early rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *SafetyWallTest::Field::checkPathFree = sub { 0 };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the plugin does not step through an obstacle');
	done_testing;
};

subtest 'a dry replacement cannot unblock a water-dependent attack' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { $_[1] == 5 && $_[2] == 9 };
	my $boss = wallFight(monster_0_preferWater => 1);
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the new cell must meet the configured water preference for Water Ball');
	done_testing;
};

done_testing;
