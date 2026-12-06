use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWallTest::Planner qw(state_with);
use SafetyWall::Geometry qw(cellDistance);
use SafetyWall::Plugin;
use SafetyWall::Planner;

sub landProtector {
	for my $x (4 .. 6) {
		for my $y (8 .. 10) {
			my $id = "land-$x-$y";
			$Globals::spells{$id} = { ID => $id, sourceID => 'sage', type => 157, pos => { x => $x, y => $y } };
		}
	}
}

subtest 'prepare a reachable wall outside the observed protected area before moving' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	landProtector();
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the first action requests a wall');
	my $target = { map { $_ => AI::args()->{$_} } qw(x y) };
	cmp_ok(cellDistance($target, { x => 5, y => 9 }), '>', 1, 'the wall is outside the observed area');
	AI::dequeue();
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 126,
		pos => $target, lvl => 10 };
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the character moves only after the wall is confirmed');
	is_deeply(AI::args(), $target, 'the confirmed wall is the destination');
	done_testing;
};

subtest 'an existing wall outside the area can be used without reagents' => sub {
	startEncounter(settings => { pattern => 'around' }, char => { gems => 0 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	landProtector();
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 126,
		pos => { x => 5, y => 7 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), 'move', 'an already confirmed wall remains usable without a cast');
	is_deeply(AI::args(), { x => 5, y => 7 }, 'the destination is outside the protected land');
	done_testing;
};

subtest 'an inaccessible area yields to OpenKore' => sub {
	startEncounter(settings => { pattern => 'around' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	for my $x (0 .. 14) {
		for my $y (0 .. 15) {
			my $id = "land-$x-$y";
			$Globals::spells{$id} = { ID => $id, type => 157, pos => { x => $x, y => $y } };
		}
	}
	hook('AI_start');
	is(AI::action(), '', 'no unconfirmed wall or unsafe move is queued');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'OpenKore can choose combat actions');
	done_testing;
};

subtest 'removed protected land no longer blocks the standing cell' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around' }, char => { gems => 0 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	landProtector();
	hook('AI_start');
	is(AI::action(), '', 'without a wall or resources the plugin yields');
	%Globals::spells = ();
	$Globals::char->{gems} = 5;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a wall is requested after the effect disappears');
	is_deeply({ map { $_ => AI::args()->{$_} } qw(x y) }, { x => 5, y => 9 }, 'the original cell becomes usable');
	done_testing;
};

subtest 'protected land does not override a fixed hold anchor' => sub {
	startEncounter(settings => { pattern => 'hold', monster_0_holdCells => 1, monster_0_holdAnchor => '5 9' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	landProtector();
	hook('AI_start');
	is(AI::action(), '', 'the plugin does not leave the requested hold cell');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }), 'OpenKore regains control');
	done_testing;
};

subtest 'searching outside a large area avoids unnecessary path checks' => sub {
	my $checks = 0;
	my $protected = sub { abs($_[0] - 20) <= 5 && abs($_[1] - 20) <= 5 };
	my $state = state_with(me => { x => 20, y => 20 }, threat => { x => 21, y => 20 },
		walls => [], engaged => 1, footing => undef, walkable => sub { 1 },
		blocked => $protected, landProtected => $protected, canStep => sub { ++$checks; 1 });
	my $action = SafetyWall::Planner->new(pattern => 'around')->decide($state);
	is($action->{type}, 'wall', 'a wall can be placed outside the area');
	cmp_ok($checks, '<=', 10, 'the planner stops checking paths after finding a nearby eligible cell');
	done_testing;
};

done_testing;
