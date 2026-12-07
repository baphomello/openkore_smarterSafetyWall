use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWallTest::Planner qw(hug_state);
use SafetyWallTest::Guard qw(wallFight);
use SafetyWall::Plugin;
use SafetyWall::Planner;

sub startFight {
	my %options = @_;
	startEncounter(settings => { pattern => 'around', monster_0_hits => 100,
		monster_1 => 1147, monster_1_hits => 20, %options });
	my $maya = bless { ID => 'maya', nameID => 1147, x => 8, y => 9,
		dmgToYou => 1 }, 'SafetyWallTest::Actor';
	push @$Globals::monstersList, $maya;
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{current} = { ID => 'current', sourceID => 'char', type => 126,
		pos => { x => 5, y => 9 }, lvl => 10 };
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 126,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	return ($plugin, $maya);
}

subtest 'two engaged monsters use a conservative shared wall budget' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startFight();
	for my $i (1 .. 18) {
		hook('packet_attack', { sourceID => $i % 2 ? 'boss' : 'maya', targetID => 'char', dmg => 0 });
	}
	$now += 6;
	hook('AI_start');
	is(AI::action(), 'move', 'the lower configured budget triggers a replacement even when the closer monster has hits 100');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the character moves to the confirmed wall');
	done_testing;
};

subtest 'a reload applies updated budgets to threats that have left sight' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight();
	hook('packet_attack', { sourceID => 'maya', targetID => 'char', dmg => 0 }) for 1 .. 9;
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	$SafetyWallTest::OpenKore::settings{monster_1_hits} = 10;
	$plugin->load('fixture');
	$now += 6;
	hook('AI_start');
	is(AI::action(), 'move', 'the updated budget applies to attacks already observed on the wall');
	done_testing;
};

subtest 'an engaged second monster constrains a wall before its first observed attack' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startFight();
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 }) for 1 .. 18;
	$now += 6;
	hook('AI_start');
	is(AI::action(), 'move', 'the second engaged monster can break the wall sooner');
	done_testing;
};

subtest 'an unknown recent attacker constrains a newly reached wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight();
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	$Globals::char->{x} = 9;
	hook('packet_attack', { sourceID => 'player', targetID => 'char', dmg => 0 });
	$Globals::char->{x} = 5;
	for (1 .. 8) {
		$now += .5;
		hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 });
	}
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'an unprofiled attacker uses the conservative wall-level budget');
	done_testing;
};

subtest 'an unlisted attacker contributes its observed damage estimate' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight(monster_0_damage => 100);
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	hook('packet_attack', { sourceID => 'player', targetID => 'char', dmg => 8000 });
	is($plugin->{encounter}->state($now)->{meleeDamage}, 8000, 'observed damage from a player is included conservatively');
	done_testing;
};

subtest 'a nearby unlisted aggressor is included without replacing the configured target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight();
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	push @$Globals::monstersList, bless { ID => 'add', nameID => 1048, x => 6, y => 8,
		dmgToYou => 1 }, 'SafetyWallTest::Actor';
	hook('mainLoop_post');
	my $state = $plugin->{encounter}->state($now);
	is($state->{threat}{id}, 'boss', 'the listed boss remains the positioning target');
	ok(scalar(grep { $_->{id} eq 'add' } @{ $state->{threats} }), 'the unlisted aggressor still affects protection');
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 }) for 1 .. 9;
	$now += 6;
	hook('AI_start');
	is(AI::action(), 'move', 'the unprofiled aggressor uses the conservative wall-level budget');
	done_testing;
};

subtest 'an unlisted passive monster the character attacked does not reduce the wall budget' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight();
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	push @$Globals::monstersList, bless { ID => 'egg', nameID => 1048, x => 6, y => 8,
		dmgFromYou => 1 }, 'SafetyWallTest::Actor';
	hook('mainLoop_post');
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 }) for 1 .. 18;
	$now += 6;
	hook('AI_start');
	is(AI::action(), '', 'an add that has not attacked does not replace the configured boss budget');
	done_testing;
};

subtest 'a boss attacking the character guides defense over a passive listed target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my ($plugin, $maya) = startFight(monster_1 => 1048, monster_1_hits => 11);
	@$Globals::monstersList = grep { $_->{ID} ne $maya->{ID} } @$Globals::monstersList;
	$Globals::monstersList->[0]{x} = 8;
	push @$Globals::monstersList, bless { ID => 'egg', nameID => 1048, x => 6, y => 9,
		dmgFromYou => 1 }, 'SafetyWallTest::Actor';
	hook('mainLoop_post');
	is($plugin->{encounter}->state($now)->{threat}{id}, 'boss', 'the actual aggressor takes defensive priority');
	done_testing;
};

subtest 'wall hug checks knockback from every nearby attacker' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', wallHug => 1);
	my $state = hug_state(threat => { x => 2, y => 4 }, hits => 100, attackRate => 0,
		threats => [{ x => 2, y => 4 }, { x => 1, y => 3 }]);
	ok(!$planner->covers($state, 1), 'a second monster can push the character away from the map wall');
	done_testing;
};

subtest 'a guarded attack can rotate when the positioning threat is different' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight(monster_1 => 1147, monster_1_hits => 20);
	$boss->{x} = 8;
	push @$Globals::monstersList, bless { ID => 'maya', nameID => 1147, x => 6, y => 9,
		dmgToYou => 1 }, 'SafetyWallTest::Actor';
	ok(!hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'the current wall cannot cover the attack');
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the confirmed wall can serve the attack even while the nearer monster guides positioning');
	done_testing;
};

subtest 'a changed attack target cancels an obsolete rotation' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = wallFight(monster_1 => 1147, monster_1_hits => 20);
	push @$Globals::monstersList, bless { ID => 'maya', nameID => 1147, x => 6, y => 8,
		dmgToYou => 1 }, 'SafetyWallTest::Actor';
	hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
	hook('AI::Attack::main', { target => $boss });
	hook('mainLoop_post');
	$Globals::ai_seq_args[0]{ID} = 'maya';
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'attack', 'an old attack intent cannot move after OpenKore changes target');
	done_testing;
};

done_testing;
