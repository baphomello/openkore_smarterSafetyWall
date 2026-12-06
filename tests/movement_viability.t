use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(state_with wall is_action hug_state);

subtest 'a normal replacement skips an unreachable confirmed wall' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around');
	my $state = state_with(engaged => 1, hits => 10,
		walls => [wall(3, 1, attacks => 9), wall(4, 1), wall(3, 2)],
		canStep => sub { $_[0]{x} != 4 });
	is_action($planner->decide($state), 'move', { x => 3, y => 2 },
		'the reachable confirmed wall is preferred');
	done_testing;
};

subtest 'an unreachable replacement is not used when casting is unavailable' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around');
	my $state = state_with(engaged => 1, hits => 10, canCast => 0,
		walls => [wall(3, 1, attacks => 9), wall(4, 1)], canStep => sub { 0 });
	is($planner->decide($state), undef, 'no movement is requested when no wall can be reached');
	done_testing;
};

subtest 'a suppressed replacement is never used as an emergency spare' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around');
	my $protected = sub { $_[0] == 4 && $_[1] == 1 };
	my $state = state_with(engaged => 1, hits => 10, canCast => 0,
		walls => [wall(3, 1, attacks => 9), wall(4, 1)],
		landProtected => $protected, blocked => $protected);
	is($planner->decide($state), undef, 'a wall suppressed by Land Protector cannot protect the character');
	done_testing;
};

subtest 'an unusable standing cell searches only reachable alternatives' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around');
	my $state = state_with(engaged => 1, walls => [],
		blocked => sub { $_[0] == 3 && $_[1] == 1 }, canStep => sub { $_[0]{x} != 2 });
	my $action = $planner->decide($state);
	is($action->{type}, 'move', 'the plugin seeks another standing cell');
	ok($state->{canStep}->($action), 'the selected cell can be reached');
	done_testing;
};

subtest 'a replacement is not prepared where it cannot be reached' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'around', spareHits => 0);
	my $state = state_with(engaged => 1, hits => 10, attackRate => 0,
		walls => [wall(3, 1, attacks => 5)], canStep => sub { 0 });
	is($planner->decide($state), undef, 'no replacement is cast when every step is blocked');
	done_testing;
};

subtest 'an explicit hold anchor is not prepared when it cannot be reached' => sub {
	my $planner = SafetyWall::Planner->new(pattern => 'hold', holdCells => 1, holdAnchor => '1 9', wallDistance => 1, dist => 14);
	my $state = hug_state(me => { x => 1, y => 8 }, threat => { x => 3, y => 8 }, walls => [],
		engaged => 1, canStep => sub { 0 }, holdStrip => [{ x => 1, y => 9 }]);
	is($planner->decide($state), undef, 'the anchor is not cast on when the step cannot succeed');
	done_testing;
};

done_testing;
