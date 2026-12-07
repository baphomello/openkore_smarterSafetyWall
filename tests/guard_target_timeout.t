use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(hook);
use SafetyWallTest::Guard qw(wallFight);

subtest 'an eligible guarded attack keeps its target while protection is pending' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'the guard delays the attack');
	ok(!defined $Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time},
		'the timeout is cleared before OpenKore can drop the target in this same cycle');
	done_testing;
};

subtest 'a skill for another monster does not preserve an invalid target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_0_monsters} = '1048';
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	is($Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time}, 94,
		'OpenKore retains its normal timeout when the denied skill cannot target this monster');
	done_testing;
};

subtest 'a guarded cooldown remains a valid OpenKore fallback' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	local *Misc::skillOnCooldown = sub { 1 };
	my $boss = wallFight();
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	ok(!defined $Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time},
		'OpenKore can wait for a matching skill on cooldown without dropping its target');
	done_testing;
};

subtest 'an attack delayed before entering a wall keeps its target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($boss, $plugin) = wallFight();
	$Globals::char->{x} = 4;
	$plugin->{encounter}->endCycle;
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'the uncovered attack waits for protection');
	ok(!defined $Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time},
		'the temporary delay is recorded before OpenKore checks the timeout');
	done_testing;
};

subtest 'an eligible timed combo keeps its target without causing early rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::AttackEligibility::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'MG_FIREBOLT';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{combo_state} = { source_skill => 19, target_id => 'boss', delay => 1, expires_at => 101 };
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 });
	ok(!defined $Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time},
		'a matching, active timed combo is treated as an eligible attack method');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the active timed combo does not trigger an early rotation');
	done_testing;
};

subtest 'a legacy timed combo also keeps its target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'MG_FIREBOLT';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{last_skill_used} = 19;
	$Globals::char->{combo_packet} = 200;
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 });
	ok(!defined $Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time},
		'the older combo packet remains compatible');
	done_testing;
};

subtest 'an expired timed combo does not preserve an invalid target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::AttackEligibility::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'MG_FIREBOLT';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{combo_state} = { source_skill => 19, target_id => 'boss', delay => 1, expires_at => 99 };
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 });
	is($Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time}, 94,
		'the ordinary timeout applies when the combo window has expired');
	done_testing;
};

subtest 'a different preceding skill does not preserve an invalid combo target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::AttackEligibility::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'MG_FIREBOLT';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{combo_state} = { source_skill => 86, target_id => 'boss', delay => 1, expires_at => 101 };
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	hook('checkSelfCondition', { prefix => 'attackComboSlot_0', return => 1 });
	is($Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time}, 94,
		'Water Ball does not satisfy an afterSkill condition for Fire Bolt');
	done_testing;
};

done_testing;
