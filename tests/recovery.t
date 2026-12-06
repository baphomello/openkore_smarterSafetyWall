use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall state_with is_action hug_state);
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWall::Transition;

subtest 'a configured cast takes priority after displacement' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'cast');
	my $state = state_with(walls => [wall(4, 1)], engaged => 1);
	is_action($planner->decide($state), 'wall', { x => 3, y => 1 },
		'cast a new wall underfoot even when another is nearby');
	done_testing;
};

subtest 'automatic recovery chooses a faster cast' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'auto');
	my $state = state_with(walls => [wall(7, 1)], engaged => 1, walkSpeed => .3, placementSeconds => .5);
	is_action($planner->decide($state), 'wall', { x => 3, y => 1 },
		'a half-second cast beats a four-cell walk at 0.3 seconds per cell');
	done_testing;
};

subtest 'an unreachable old wall is not chosen when casting is impossible' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'auto');
	my $state = state_with(walls => [wall(4, 1)], engaged => 1, canCast => 0, canStep => sub { 0 });
	is($planner->decide($state), undef, 'yield when neither recovery action is available');
	done_testing;
};

subtest 'automatic recovery chooses the fastest reachable wall' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'auto');
	my $state = state_with(walls => [wall(6, 3), wall(6, 1)], engaged => 1,
		walkSpeed => .2, placementSeconds => 2);
	is_action($planner->decide($state), 'move', { x => 6, y => 1 },
		'three straight steps beat three steps with diagonals');
	done_testing;
};

subtest 'recovery falls back when a preferred option is unavailable' => sub {
	my $cast = SafetyWall::Planner->new(pattern => 'around', recovery => 'cast');
	is_action($cast->decide(state_with(walls => [wall(4, 1)], engaged => 1, canCast => 0)),
		'move', { x => 4, y => 1 }, 'return to a wall when a cast is unavailable');
	my $return = SafetyWall::Planner->new(pattern => 'around', recovery => 'return');
	is_action($return->decide(state_with(walls => [wall(4, 1)], engaged => 1, canStep => sub { 0 })),
		'wall', { x => 3, y => 1 }, 'cast when the old wall cannot be reached');
	is_action($return->decide(state_with(walls => [wall(7, 1, age => 43)], engaged => 1, walkSpeed => 2)),
		'wall', { x => 3, y => 1 }, 'do not return to a wall expected to expire during the walk');
	done_testing;
};

subtest 'displacement can leave the configured activation range' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'return');
	my $state = state_with(walls => [wall(7, 1)], engaged => 1, threat => { x => 18, y => 1 });
	is_action($planner->decide($state), 'move', { x => 7, y => 1 }, 'return while the engaged threat is farther away');
	done_testing;
};

subtest 'a recent displacement can recover beyond range after the old wall disappears' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', distance => 4, recovery => 'cast' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 126,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), '', 'the character starts protected and engaged');
	delete $Globals::spells{wall};
	$Globals::char->{x} = 12;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the displaced character can cast even after the old wall disappears');
	is_deeply({ map { $_ => (AI::args() || {})->{$_} } qw(x y) }, { x => 12, y => 9 }, 'the new wall is underfoot');
	AI::dequeue();
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 126,
		pos => { x => 12, y => 9 }, lvl => 10 };
	$now += .2;
	hook('AI_start');
	ok($plugin->{encounter}->engagedNearby($plugin->{encounter}->state($now)), 'the engagement remains protected briefly after recovery');
	$now += 6;
	hook('AI_start');
	ok(!$plugin->{encounter}->engagedNearby($plugin->{encounter}->state($now)), 'the out-of-range recovery grace is bounded');
	done_testing;
};

subtest 'a monster retreating outside range does not simulate displacement' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = startEncounter(settings => { pattern => 'around', distance => 4, recovery => 'cast' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 126,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	delete $Globals::spells{wall};
	$boss->{x} = 12;
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the activation range still applies when the character did not move');
	done_testing;
};

subtest 'recovery respects an anchored hold' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'hold', holdAnchor => '1 7', wallDistance => 1, recovery => 'cast');
	my $state = hug_state(me => { x => 3, y => 7 }, threat => { x => 3, y => 8 },
		walls => [wall(1, 7)], holdStrip => [{ x => 1, y => 7 }], engaged => 1);
	is_action($planner->decide($state), 'move', { x => 1, y => 7 }, 'return when the displaced cell violates the hold anchor');
	done_testing;
};

subtest 'automatic recovery learns how fast the server confirms a wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', recovery => 'auto' }, char => { walk_speed => .3 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'the first wall is requested');
	AI::dequeue();
	$now += .2;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	$Globals::char->{x} = 9;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a learned fast confirmation beats walking four slow cells');
	is_deeply(AI::args(), { skillHandle => 'MG_SAFETYWALL', level => 10, x => 9, y => 9 },
		'the replacement is requested at the displaced position');
	done_testing;
};

subtest 'an occupied wall is not selected as a recovery destination' => sub {
	my $now = 100;
	no warnings qw(redefine once);
	local *SafetyWall::Plugin::time = sub { $now };
	local *Misc::isCellOccupied = sub { 1 };
	startEncounter(settings => { pattern => 'around', recovery => 'return' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a new wall is requested instead of moving into an occupied cell');
	is_deeply(AI::args(), { skillHandle => 'MG_SAFETYWALL', level => 10, x => 5, y => 9 },
		'the new wall is cast underfoot');
	done_testing;
};

subtest 'a longer recovery walk gets enough time to finish' => sub {
	my $transition = SafetyWall::Transition->new;
	my $state = state_with(walking => 1);
	$transition->start({ type => 'move', x => 7, y => 1, travelSeconds => 4 }, $state, 100);
	is($transition->pending($state, 104), 'move', 'the step remains pending after its estimated travel time');
	is($transition->pending($state, 106), undef, 'the step times out after the confirmation grace');
	done_testing;
};

done_testing;
