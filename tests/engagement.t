use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook messages);
use SafetyWall::Plugin;

sub beginEncounter {
	my $monster = startEncounter(@_);
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'smarterSafetyWall.txt');
	$plugin->load;
	return $monster;
}

sub attackAllowed {
	return hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
}

sub routeAllowed {
	return !hook('route_before_move', { args => { attackID => 'boss' }, return => 0 });
}

sub selfSkillAllowed {
	return hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 });
}

sub confirmWall {
	my ($x, $y) = @_;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => $x, y => $y }, lvl => 10 };
}

subtest 'OpenKore can continue an engagement without Blue Gemstones' => sub {
	my $monster = beginEncounter(char => { gems => 0 });
	@Globals::ai_seq = ('route');
	@Globals::ai_seq_args = ({ attackID => 'boss' });
	ok(hook('checkMonsterAutoAttack', { monster => $monster, return => 1 }), 'the target is allowed');
	ok(attackAllowed(), 'the attack skill is allowed');
	ok(routeAllowed(), 'the attack route is allowed');
	hook('AI_start');
	is(AI::action(), 'route', 'the attack route stays in the queue');
	done_testing;
};

subtest 'the hooks tolerate a skill slot without a configured identifier' => sub {
	beginEncounter(char => { gems => 0 });
	delete $Globals::config{attackSkillSlot_0};
	ok(attackAllowed(), 'the empty slot does not interrupt OpenKore');
	done_testing;
};

subtest 'an unreachable hold anchor does not block combat' => sub {
	my $monster = beginEncounter(settings => {
		monster_0_pattern => 'hold', monster_0_wallDistance => 1, monster_0_holdAnchor => '1 9',
	});
	ok(hook('checkMonsterAutoAttack', { monster => $monster, return => 1 }), 'the target is allowed');
	ok(attackAllowed(), 'the attack skill is allowed');
	ok(routeAllowed(), 'the attack route is allowed');
	hook('AI_start');
	is(AI::action(), '', 'no wall is attempted outside the hold conditions');
	done_testing;
};

subtest 'OpenKore can wait for a wall the plugin can actually cast' => sub {
	my $monster = beginEncounter();
	ok(!hook('checkMonsterAutoAttack', { monster => $monster, return => 1 }), 'target waits for the first wall');
	ok(!attackAllowed(), 'the attack skill waits for protection');
	hook('AI_start');
	is(AI::args()->{skillHandle}, 'MG_SAFETYWALL', 'the plugin queues the wall');
	done_testing;
};

subtest 'an unconfirmed wall releases combat after the cast window' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	beginEncounter();
	hook('AI_start');
	is(AI::args()->{skillHandle}, 'MG_SAFETYWALL', 'the plugin queues a wall');
	AI::dequeue();
	$Globals::char->{gems} = 0;
	ok(!attackAllowed(), 'combat waits for an already requested wall');
	$now += 6.1;
	ok(attackAllowed(), 'combat resumes once the wall confirmation is overdue');
	ok(routeAllowed(), 'walking resumes too');
	$Globals::char->{gems} = 5;
	hook('AI_start');
	is(AI::action(), '', 'an overdue request does not immediately trigger another cast');
	$now += 4;
	hook('AI_start');
	is(AI::args()->{skillHandle}, 'MG_SAFETYWALL', 'protection can be attempted again after the retry delay');
	done_testing;
};

subtest 'a rejected wall releases combat before its deadline' => sub {
	beginEncounter();
	hook('AI_start');
	is(AI::args()->{skillHandle}, 'MG_SAFETYWALL', 'the plugin queues a wall');
	AI::dequeue();
	hook('packet_skillfail', { skillID => 12, cause => 0 });
	ok(attackAllowed(), 'combat can continue after the server rejects the wall');
	ok(routeAllowed(), 'walking can continue after the rejection');
	done_testing;
};

subtest 'an unprotected approach does not take over without cast resources' => sub {
	beginEncounter(
		char => { gems => 0, x => 1, y => 8 },
		monster => { dmgToYou => 0, x => 3, y => 8 },
		settings => { monster_0_pattern => 'hold', monster_0_holdAnchor => '1 9' },
	);
	hook('AI_start');
	is(AI::action(), '', 'the plugin leaves the approach to OpenKore');
	done_testing;
};

subtest 'an existing replacement remains usable without cast resources' => sub {
	beginEncounter(char => { gems => 0 });
	confirmWall(5, 8);
	hook('AI_start');
	is(AI::action(), 'move', 'takes the step onto an already confirmed wall');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the step goes to the protected cell');
	done_testing;
};

subtest 'the plugin leaves a previously sent skill in the OpenKore queue' => sub {
	beginEncounter();
	@Globals::ai_seq = ('skill_use');
	@Globals::ai_seq_args = ({ skillHandle => 'AL_TELEPORT', skill_used => 1 });
	hook('AI_start');
	is(AI::args()->{skillHandle}, 'AL_TELEPORT', 'the already sent skill keeps its place until OpenKore processes it');
	done_testing;
};

subtest 'a previous ground spell hit cannot unlock a new cast' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	beginEncounter();
	hook('packet/skill_cast', { sourceID => 'char', targetID => "\0" x 4, skillID => 89, wait => 3440 });
	# OpenKore discards the actor's cast when a periodic hit is attributed to it.
	$now += 1.5;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89, damage => 100 });
	hook('AI_start');
	is(AI::action(), '', 'the plugin waits even when two casts use the same skill');
	$now += 2;
	hook('packet_skilluse', { sourceID => 'char', targetID => '', skillID => 89 });
	hook('AI_start');
	is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL', 'the wall is queued when the cast completes');
	done_testing;
};

subtest 'a server cancellation releases the interrupted wall immediately' => sub {
	beginEncounter();
	hook('AI_start');
	AI::dequeue();
	hook('packet/skill_cast', { sourceID => 'char', skillID => 12, wait => 250 });
	hook('packet_castCancelled', { sourceID => 'boss' });
	ok(!attackAllowed(), 'another actor cancelling does not release the wall');
	hook('packet_castCancelled', { sourceID => 'char' });
	ok(attackAllowed(), 'the actual wall cancellation releases combat');
	ok(routeAllowed(), 'the actual wall cancellation releases the route');
	done_testing;
};

subtest 'a completed instant cast can still have an action animation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	beginEncounter(char => { attack_delay => 410 });
	hook('packet/skill_cast', { sourceID => 'char', targetID => "\0" x 4, skillID => 92, wait => 0 });
	hook('packet_skilluse', { sourceID => 'char', targetID => '', skillID => 92 });
	$now += .48;
	hook('AI_start');
	is(AI::action(), '', 'an expired post-delay icon does not end the animation');
	$now += .16;
	hook('AI_start');
	is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL', 'the wall can be queued after the animation');
	done_testing;
};

subtest 'ordinary OpenKore walking does not veto an unguarded self skill' => sub {
	beginEncounter(char => { walking => 1 });
	confirmWall(5, 9);
	hook('AI_start');
	ok(selfSkillAllowed(), 'a self skill stays available during ordinary walking');
	done_testing;
};

subtest 'a defensive step preserves self skills and delays attacks until arrival' => sub {
	beginEncounter();
	confirmWall(5, 8);
	hook('AI_start');
	is(AI::action(), 'move', 'the plugin requests a step onto the confirmed replacement');
	$Globals::char->{walking} = 1;
	ok(!attackAllowed(), 'attack waits during the defensive step');
	ok(selfSkillAllowed(), 'an unguarded self skill remains available');
	$Globals::char->{y} = 8;
	ok(!attackAllowed(), 'attack waits until movement finishes even at the destination cell');
	AI::dequeue();
	$Globals::char->{walking} = 0;
	ok(attackAllowed(), 'the attack can start after reaching the wall');
	done_testing;
};

subtest 'protection failure is reported without repeating it every cycle' => sub {
	my $now = 200;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	beginEncounter(char => { gems => 0 });
	hook('AI_start');
	$now++;
	hook('AI_start');
	is(scalar(grep { /protection unavailable.*OpenKore/i } messages()), 1,
		'only one notice is logged during repeated unprotected cycles');
	done_testing;
};

done_testing;
