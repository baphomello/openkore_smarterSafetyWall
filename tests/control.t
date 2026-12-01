use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook messages);
use SafetyWall::Plugin;

sub loadPlugin {
	startEncounter(@_);
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	return $plugin;
}

sub attackAllowed {
	return hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
}

subtest 'a locked character still needs coverage when a replacement is viable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	loadPlugin(settings => { monster_0_hits => 5 });
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 }) for 1 .. 5;
	ok(!attackAllowed(), 'a worn wall cannot cover the configured attack');
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 600 });
	$Globals::char->{statuses}{EFST_POSTDELAY} = 1;
	ok(!attackAllowed(), 'the active lock and global delay do not bypass coverage');
	ok(hook('checkSelfCondition', { prefix => 'useSelf_skill_0', return => 1 }), 'ordinary Heal remains available');
	$Globals::char->{gems} = 0;
	ok(attackAllowed(), 'combat remains available when the wall cannot be replaced');
	done_testing;
};

subtest 'Water Ball lock comes from its own cast and damage' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	my $plugin = loadPlugin();
	my $kore = $plugin->{kore};
	$Globals::spells{dummy} = { ID => 'dummy', sourceID => 'char', type => 0x86, pos => { x => 5, y => 9 } };
	is($kore->lockingSkill, undef, 'a generic ground unit without range does not identify a volley');
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 86, wait => 500 });
	$now += .5;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 86 });
	is($kore->lockingSkill, 'WZ_WATERBALL', 'the window after the cast covers the first hit');
	$now += .17;
	hook('packet/skill_use', { sourceID => 'char', targetID => 'boss', skillID => 86, src_speed => 420 });
	$now += .4;
	is($kore->lockingSkill, 'WZ_WATERBALL', 'the last hit keeps its action delay');
	$now += .1;
	is($kore->lockingSkill, undef, 'a stale unrelated unit cannot extend the lock');
	hook('packet/skill_use', { sourceID => 'char', targetID => 'boss', skillID => 86, src_speed => 420 });
	hook('Network::Receive::map_changed');
	is($kore->lockingSkill, undef, 'changing maps drops the previous volley');
	done_testing;
};

subtest 'defense runs before the automatic attack phase when a lock clears' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	loadPlugin();
	hook('AI_start', {state => 1});
	is(AI::action(), '', 'manual AI retains the queue');
	hook('packet/skill_cast', {sourceID => 'char', targetID => 'boss', skillID => 89, wait => 50});
	hook('AI_start', {state => 2});
	is(AI::action(), '', 'automatic AI waits for the server lock');
	$now += .06;
	hook('AI_start', {state => 2});
	is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL',
		'the wall is queued on the first unlocked cycle');
	done_testing;
};

subtest 'the same protection calculation is shared across a single AI cycle' => sub {
	my $now = 100;
	my $decisions = 0;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $decide = SafetyWall::Planner->can('decide');
	local *SafetyWall::Planner::decide = sub { ++$decisions; $decide->(@_) };
	my $target = startEncounter(settings => {footing => 'water'});
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	ok(attackAllowed(), 'a dry map leaves combat to OpenKore');
	ok(hook('checkMonsterAutoAttack', {monster => $target, return => 1}), 'the same target remains available');
	ok(!hook('route_before_move', {args => {attackID => 'boss'}, return => 0}), 'the same route is available');
	is($decisions, 1, 'the three hooks reuse the unsuccessful search');
	hook('mainLoop_post');
	$now += 1;
	hook('AI_start');
	is($decisions, 2, 'the next cycle uses a fresh plan');
	done_testing;
};

subtest 'repeated server rejections leave longer windows for ordinary combat' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	loadPlugin();
	hook('AI_start');
	is(AI::action(), 'skill_use', 'first wall request');
	AI::dequeue();
	hook('packet_skillfail', {skillID => 12, cause => 5});
	$now += 3.1;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the first retry retains its short delay');
	AI::dequeue();
	hook('packet_skillfail', {skillID => 12, cause => 5});
	$now += 3.1;
	hook('AI_start');
	is(AI::action(), '', 'the second rejection keeps combat free for longer');
	ok(attackAllowed(), 'the combat slot remains available during backoff');
	$now += 3.1;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'defense retries once the longer delay expires');
	done_testing;
};

subtest 'manual client movement and explicit coverage queries coexist' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $plugin = loadPlugin();
	@Globals::ai_seq = ('clientSuspend');
	@Globals::ai_seq_args = ({});
	hook('AI_start');
	is(AI::action(), 'clientSuspend', 'the native player retains manual control');
	AI::dequeue();
	ok(!SafetyWall::Plugin::covers('WZ_STORMGUST'), 'a listed threat without a wall fails the macro coverage check');
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	ok(SafetyWall::Plugin::covers('WZ_STORMGUST'), 'a server-confirmed wall is visible before the next AI tick');
	delete $Globals::spells{wall};
	ok(!SafetyWall::Plugin::covers('WZ_STORMGUST'), 'removing the wall invalidates the coverage query immediately');
	$plugin->unload;
	ok(SafetyWall::Plugin::covers('WZ_STORMGUST'), 'the macro may proceed after the plugin is unloaded');
	done_testing;
};

subtest 'a guarded Water Ball waits for the wet replacement' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { 1 };
	loadPlugin(settings => { monster_0_pattern => 'around', monster_0_preferWater => 1 });
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	ok(attackAllowed(), 'the cast fits on the initial wall');
	hook('packet_skillfail', { skillID => 86, cause => 0 });
	ok(!attackAllowed(), 'the same cast is held after the server rejects the cell');
	ok(hook('checkSelfCondition', {prefix => 'useSelf_skill_0', return => 1}), 'Heal still belongs to OpenKore');
	$now += .2;
	hook('AI_start');
	is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL', 'a wet replacement is queued');
	done_testing;
};

subtest 'persistent coverage denials warn without changing combat rules' => sub {
	my $now = 95.25;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	loadPlugin(settings => { monster_0_pattern => 'around', monster_0_hits => 11 });
	my $miss = { sourceID => 'boss', targetID => 'char', dmg => 0,
		type => Network::PacketParser::ACTION_ATTACK_LUCKY() };
	for (1 .. 10) {
		hook('packet_attack', $miss);
		$now += .5;
	}
	$now -= .25;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	my $notices = sub { return grep { /Guard delayed/ } messages() };
	my $denied = !attackAllowed();
	is(scalar $notices->(), 0, 'the first denial is quiet');
	for (1 .. 22) {
		$now += .25;
		hook('packet_attack', $miss);
		$now += .25;
		$denied = 0 if attackAllowed();
	}
	ok($denied, 'a fresh wall does not cover Water Ball at this attack rate');
	my @notices = $notices->();
	is(scalar @notices, 2, 'one notice per five seconds of repeated denials');
	like($notices[0], qr/WZ_WATERBALL.*4\.00 s.*2\.00 attacks\/s/, 'notice names the skill and gives the estimated lock and rate');
	$now += 6;
	ok(attackAllowed(), 'the existing wall covers the cast when the attack rate falls');
	hook('packet_attack', $miss) for 1 .. 10;
	ok(!attackAllowed(), 'the guard still applies when pressure returns');
	is(scalar $notices->(), 2, 'a new wait starts quietly after coverage recovers');
	done_testing;
};

done_testing;
