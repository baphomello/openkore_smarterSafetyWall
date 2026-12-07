use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWall::Cycle;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall state_with is_action tile);

my $cycle = SafetyWall::Cycle->new;
my $planner = SafetyWall::Planner->new(pattern => 'around', recovery => 'return');
my $state = state_with(planner => $planner, engaged => 1,
	threat => { id => 'boss', x => 2, y => 2, engaged => 1 }, walls => [wall(4, 1)]);
is_action($cycle->calculate('decide', $state), 'move', { x => 4, y => 1 },
	'ordinary displacement returns to the existing wall');
is_action($cycle->calculate('decide', { %$state, retreat => 1 }), 'wall', { x => 3, y => 1 },
	'an observed retreat changes the decision even in the same cycle');

my $waterCycle = SafetyWall::Cycle->new;
my $waterState = state_with(planner => SafetyWall::Planner->new(pattern => 'around', preferWater => 1),
	engaged => 1, threat => { id => 'boss', x => 2, y => 2, engaged => 1 },
	water => sub { tile(@_) eq '~' }, attackRate => .1, castSeconds => .2);
is($waterCycle->calculate('decide', $waterState), undef, 'the fresh wall is kept before water failures');
my $recovery = $waterCycle->calculate('decide', { %$waterState, waterConcern => 1 });
is($recovery && $recovery->{type}, 'wall', 'new water observations invalidate the shared decision');

subtest 'wall age is a cycle snapshot' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around');
	my $state = state_with(planner => $planner, engaged => 1,
		threat => { id => 'boss', x => 2, y => 2, engaged => 1 },
		attackRate => .1, castSeconds => .2, walls => [wall(3, 1, age => 24.99)]);
	my $cycle = SafetyWall::Cycle->new;
	is($cycle->calculate('decide', $state), undef, 'the first decision waits for the halfway point');
	my $later = { %$state, walls => [wall(3, 1, age => 25.01)] };
	is($cycle->calculate('decide', $later), undef, 'the same cycle retains its wall snapshot');
	is_action(SafetyWall::Cycle->new->calculate('decide', $later), 'wall', undef,
		'the next cycle observes the crossed halfway point');
	done_testing;
};

done_testing;
