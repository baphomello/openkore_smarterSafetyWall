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
	groundUnit('party-wall', 126, 'party', 5, 9);
	groundUnit('pneuma', 133, 'party', 4, 8);
	hook('AI_start');
	is(AI::action(), 'move', 'an occupied standing cell requires a different position');
	my $cell = AI::args() || { x => 5, y => 9 };
	ok(cellDistance($cell, { x => 4, y => 8 }) > 1, 'the target cell clears the full Pneuma footprint');
};

subtest 'a reported Water Ball failure recovers while the first wall is usable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { $_[1] >= 3 && $_[1] <= 8 && $_[2] >= 7 && $_[2] <= 11 };
	beginEncounter({ monster_0_preferWater => 1 });
	groundUnit('current', 126, 'char', 5, 9);
	hook('AI_start');
	is(AI::action(), '', 'the fresh wall is kept before the failure');
	hook('packet_skillfail', { skillID => 86, cause => 0 });
	$now += 1;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the plugin prepares a replacement before moving');
	my $cell = AI::args() || { x => 5, y => 9 };
	ok(cellDistance($cell, { x => 5, y => 9 }) > 0 && $Globals::field->isWater(@$cell{qw(x y)}),
		'the replacement uses a different water cell');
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
};

done_testing;
