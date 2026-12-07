use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall is_action hug_state);

for my $pattern (qw(around hold)) {
	subtest "$pattern checks protection before preparing a replacement" => sub {
		my $planner = SafetyWall::Planner->new(pattern => $pattern, wallHug => 1, dist => 14, spareHits => 0);
		my %base = (
			me => { x => 1, y => 5 }, threat => { x => 3, y => 6 },
			walls => [wall(1, 5, attacks => 5)], hits => 10, attackRate => 1,
			holdStrip => [{ x => 1, y => 5 }, { x => 1, y => 6 }],
			water => sub { $_[0] == 1 && $_[1] == 6 },
		);
		my $cell = { x => 1, y => 6 };
		my $short = hug_state(%base, castSeconds => 2);
		my $long = hug_state(%base, castSeconds => 4);
		is_action($planner->protectApproach($short, $cell), 'wall', $cell,
			'an attack approach can get a wall when the cast fits');
		is($planner->protectApproach($long, $cell), undef,
			'an attack approach waits when protection cannot cover the cast and step');
		is_action($planner->decide({ %$short, waterConcern => 1 }), 'wall', $cell,
			'a cell with repeated failures can get a wet replacement when the cast fits');
		is($planner->decide({ %$long, waterConcern => 1 }), undef,
			'the replacement waits if it cannot be prepared safely');
		done_testing;
	};
}

done_testing;
