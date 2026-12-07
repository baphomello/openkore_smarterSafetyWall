use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(hook);
use SafetyWallTest::Guard qw(wallFight);

sub eligible {
	my ($prefix, $target) = @_;
	my $event = { prefix => $prefix, target => $target, actor => $Globals::char, defer => 0 };
	hook('AI::Attack::shouldDeferSkill', $event);
	return $event->{defer};
}

subtest 'the native hook defers only after OpenKore has selected an eligible skill' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::Attack::shouldDeferSkill = sub {};
	my $boss = wallFight();
	$Globals::ai_seq_args[0]{ai_attack_failed_give_up} = { time => 94, timeout => 6 };
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'the earlier self-condition hook leaves attack selection to OpenKore');
	ok(eligible('attackSkillSlot_0', $boss), 'the eligible guarded attack is deferred');
	is($Globals::ai_seq_args[0]{ai_attack_failed_give_up}{time}, 94,
		'the plugin leaves the no-method timer to OpenKore');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a confirmed replacement is still used for the deferred attack');
	done_testing;
};

subtest 'the native hook lets another eligible attack proceed' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::Attack::shouldDeferSkill = sub {};
	my $boss = wallFight();
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	ok(eligible('attackSkillSlot_0', $boss), 'the first guarded attack is deferred');
	ok(!eligible('attackSkillSlot_1', $boss), 'an unguarded alternative remains available');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the available attack takes precedence over early rotation');
	done_testing;
};

subtest 'an active timed combo is not used to trigger early rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::Attack::shouldDeferSkill = sub {};
	my $boss = wallFight();
	$Globals::config{attackComboSlot_0} = 'WZ_WATERBALL';
	$Globals::config{attackComboSlot_0_afterSkill} = 'MG_FIREBOLT';
	$Globals::config{attackComboSlot_0_autoCombo} = 1;
	$Globals::char->{combo_state} = { source_skill => 19, target_id => 'boss', delay => 1, expires_at => 101 };
	ok(eligible('attackComboSlot_0', $boss), 'OpenKore can defer the eligible combo');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the combo keeps ordinary replacement timing');
	done_testing;
};

subtest 'self skills and foreign actors keep their existing behavior' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::Attack::shouldDeferSkill = sub {};
	my $boss = wallFight();
	$Globals::config{useSelf_skill_0} = 'WZ_WATERBALL';
	ok(!hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 }),
		'a guarded self skill still uses the self-condition hook');
	my $event = { prefix => 'attackSkillSlot_0', target => $boss, actor => $boss, defer => 0 };
	hook('AI::Attack::shouldDeferSkill', $event);
	ok(!$event->{defer}, 'another actor does not use the character wall policy');
	done_testing;
};

subtest 'manual AI is not blocked by the native hook' => sub {
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { 100 };
	local *AI::Attack::shouldDeferSkill = sub {};
	my $boss = wallFight();
	local *AI::state = sub { 1 };
	ok(!eligible('attackSkillSlot_0', $boss), 'manual attacks are not deferred');
	done_testing;
};

subtest 'a deferred cooldown does not trigger early rotation' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	local *AI::Attack::shouldDeferSkill = sub {};
	local *Misc::skillOnCooldown = sub { 1 };
	my $boss = wallFight();
	ok(eligible('attackSkillSlot_0', $boss), 'the eligible cooldown slot is deferred');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'the cooldown alone does not spend a replacement early');
	done_testing;
};

done_testing;
