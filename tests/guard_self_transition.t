use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWallTest::Guard qw(wallFight);

subtest 'a queued self skill takes precedence over an early rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	@Globals::ai_seq = ('skill_use', 'attack');
	@Globals::ai_seq_args = ({ skillHandle => 'AL_HEAL' }, { ID => 'boss' });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the queued Heal runs before the early step');
	done_testing;
};

subtest 'a guarded self skill can use the replacement when no other action is available' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	wallFight();
	$Globals::config{useSelf_skill_0} = 'WZ_WATERBALL';
	ok(!hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 }), 'the self skill lacks coverage');
	hook('AI_post', { state => AI::AUTO });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the plugin uses the confirmed wall for the guarded self skill');
	done_testing;
};

subtest 'available self skills and items keep priority over an early step' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	for my $case (
		['self skill', sub { $Globals::config{useSelf_skill_1} = 'AL_HEAL'; hook('checkSelfCondition', { prefix => 'useSelf_skill_1', return => 1 }) }],
		['item', sub { hook('checkSelfCondition', { prefix => 'useSelf_item_0', return => 1 }) }],
		['weapon attack', sub { hook('packet_pre/sendAttack', { monID => 'boss', flag => 7 }) }],
	) {
		wallFight();
		$Globals::config{useSelf_skill_0} = 'WZ_WATERBALL';
		hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 });
		$case->[1]->();
		hook('AI_post', { state => AI::AUTO });
		hook('mainLoop_post');
		$now += .2;
		hook('AI_start');
		is(AI::action(), 'attack', "an available $case->[0] prevents an early step");
		$now += 1;
	}
	done_testing;
};

subtest 'an attack for another monster does not prevent a guarded self skill from rotating' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	$Globals::config{useSelf_skill_0} = 'WZ_WATERBALL';
	$Globals::config{attackSkillSlot_1} = 'WZ_STORMGUST';
	$Globals::config{attackSkillSlot_1_monsters} = '1048';
	hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 });
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_1', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('AI_post', { state => AI::AUTO });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'an ineligible alternative cannot keep the self skill waiting');
	done_testing;
};

subtest 'an item selected after a denied attack cancels the early step' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight();
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('checkSelfCondition', { prefix => 'useSelf_item_0', return => 1 });
	hook('AI_post', { state => AI::AUTO });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'an item selected later in the cycle prevents the early move');
	done_testing;
};

done_testing;
