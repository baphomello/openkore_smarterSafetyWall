use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWallTest::Guard qw(wallFight);

subtest 'a guard denial for another monster does not trigger a rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_0_monsters} = '1048';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'a skill configured for another monster cannot justify moving');
	done_testing;
};

subtest 'target and usage conditions still apply to a denied attack' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	for my $case (
		['excluded monster', sub { $Globals::config{attackSkillSlot_0_notMonsters} = '3975' }],
		['usage limit', sub { $Globals::config{attackSkillSlot_0_maxUses} = 1; $_[0]{skillUses}{WZ_WATERBALL} = 1 }],
		['attempt limit', sub { $Globals::config{attackSkillSlot_0_maxAttempts} = 1; $Globals::ai_seq_args[0]{attackSkillSlot_attempts}{0} = 1 }],
	) {
		my $boss = wallFight();
		$case->[1]->($boss);
		hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
		hook('AI::Attack::main', { target => $boss });
		hook('mainLoop_post');
		$now += .2;
		hook('AI_start');
		is(AI::action(), 'attack', "$case->[0] cannot justify moving");
		$now += 1;
	}
	done_testing;
};

subtest 'an alternative attack for another monster does not prevent rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	$Globals::config{attackSkillSlot_1_monsters} = '1048';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 }), 'the alternative passes its self conditions');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a skill for another monster is not an available attack');
	done_testing;
};

subtest 'an alternative attack on cooldown does not prevent rotation' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	local *Misc::skillOnCooldown = sub { $_[0]->getHandle eq 'WZ_STORMGUST' };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 }), 'the alternative passes its self conditions');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a cooldown is not an available attack');
	done_testing;
};

subtest 'an eligible guarded combo can trigger a useful rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'WZ_WATERBALL';
	$Globals::char->{last_skill_used} = 86;
	ok(!hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 }), 'the combo is guarded');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a confirmed replacement can cover the eligible combo');
	done_testing;
};

subtest 'a timed combo does not trigger an early rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{last_skill_used} = 86;
	ok(!hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 }), 'the combo is guarded');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the timed combo retains normal replacement timing');
	done_testing;
};

done_testing;
