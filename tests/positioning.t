use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWall::Geometry qw(cellDistance);

sub beginEncounter {
	startEncounter(settings => { pattern => 'around', %{ $_[0] || {} } });
	SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture')->load;
}

sub groundUnit {
	my ($id, $type, $owner, $x, $y) = @_;
	$Globals::spells{$id} = { ID => $id, sourceID => $owner, type => $type, pos => { x => $x, y => $y }, lvl => 10 };
}

subtest "other players' ground units prevent overlapping wall placement" => sub {
	beginEncounter();
	groundUnit('party-wall', 126, 'party', 6, 7);
	groundUnit('pneuma', 133, 'party', 4, 8);
	hook('AI_start');
	is(AI::action(), 'move', 'an occupied standing cell requires a different position');
	my $cell = AI::args() || { x => 5, y => 9 };
	ok(cellDistance($cell, { x => 4, y => 8 }) > 1, 'the target cell clears the full Pneuma footprint');
	ok(cellDistance($cell, { x => 6, y => 7 }) > 0, 'the target cell clears the nearby Safety Wall');
	done_testing;
};

subtest 'repeated Water Ball failures can recover while the first wall is usable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { $_[1] >= 3 && $_[1] <= 8 && $_[2] >= 7 && $_[2] <= 11 };
	beginEncounter({ monster_0_preferWater => 1 });
	groundUnit('current', 126, 'char', 5, 9);
	hook('AI_start');
	is(AI::action(), '', 'the fresh wall is kept before the failure');
	hook('packet_skillfail', { skillID => 86, cause => 0 }) for 1 .. 3;
	$now += 1;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the plugin prepares a replacement before moving');
	my $cell = AI::args() || { x => 5, y => 9 };
	ok(cellDistance($cell, { x => 5, y => 9 }) > 0 && $Globals::field->isWater(@$cell{qw(x y)}),
		'the replacement uses a different water cell');
	done_testing;
};

subtest 'a successful Water Ball clears earlier ambiguous failures' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { 1 };
	beginEncounter({ monster_0_preferWater => 1 });
	groundUnit('current', 126, 'char', 5, 9);
	hook('AI_start');
	hook('packet_skillfail', { skillID => 86, cause => 0 }) for 1 .. 2;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 86 });
	hook('packet_skillfail', { skillID => 86, cause => 0 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the previous failures do not trigger a replacement after a successful cast');
	done_testing;
};

subtest 'a location failure makes the next attempt use a different cell' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	beginEncounter();
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the original cell gets a wall request');
	AI::dequeue();
	hook('packet_skillfail', { skillID => 12, cause => 26 });
	$now += 4;
	hook('AI_start');
	is(AI::action(), 'move', 'the plugin avoids the rejected standing cell after retry delay');
	done_testing;
};

subtest 'the plugin yields to OpenKore while standing on another caster wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	for my $pattern (qw(around kite hold)) {
		my %settings = (pattern => $pattern);
		$settings{monster_0_holdAnchor} = '5 9' if $pattern eq 'hold';
		beginEncounter(\%settings);
		groundUnit('party-wall', 126, 'party', 5, 9);
		hook('AI_start');
		is(AI::action(), '', "$pattern keeps the current standing cell");
		ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
			"$pattern leaves attack selection to OpenKore");
		ok(!hook('route_before_move', { args => { attackID => 'boss' }, return => 0 }),
			"$pattern leaves ordinary routes to OpenKore");
		ok(!SafetyWall::Plugin::covers('WZ_WATERBALL'), "$pattern does not claim coverage for a long cast");

		delete $Globals::spells{'party-wall'};
		$now += .2;
		hook('AI_start');
		is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL', "$pattern resumes wall placement after removal");
	}
	done_testing;
};

subtest 'slot checks read current wall ownership within the same AI cycle' => sub {
	beginEncounter({ guard => 'none' });
	groundUnit('mine', 126, 'char', 5, 9);
	hook('AI_start');
	my $canAttack = sub { hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }) };
	ok($canAttack->(), 'the confirmed wall allows the attack');
	delete $Globals::spells{mine};
	ok(!$canAttack->(), 'an outdated ledger entry does not allow an unprotected attack');
	groundUnit('party-wall', 126, 'party', 5, 9);
	ok($canAttack->(), 'a newly visible foreign wall leaves control with OpenKore');
	done_testing;
};

done_testing;
