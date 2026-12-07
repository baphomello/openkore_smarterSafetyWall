use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall is_action hug_state hug_walkable);

# Without a suitable strip, hold keeps one cell and recasts in place.
my $holder = SafetyWall::Planner->new(pattern => 'hold', wallHug => 1, dist => 14);
my $holdState = sub { return hug_state(attackRate => 1.3, @_) };
my $hold = sub { return $holder->decide($holdState->(@_)) };
is($hold->(walls => [wall(1, 4, attacks => 9)]), undef, 'hold: a worn wall is kept, with nothing cast ahead');
is_action($hold->(walls => []), 'wall', { x => 1, y => 4 }, 'once it breaks the new wall goes on the same cell');
is_action($hold->(walls => [], threat => { x => 1, y => 5 }), 'wall', { x => 1, y => 4 }, 'even with the boss along the line: moving would not help');
my $holdCovers = sub { my $seconds = shift; return $holder->covers($holdState->(@_), $seconds) };
ok($holdCovers->(3.9), 'Storm Gust (3.9 s + 1 s after it, 7 attacks at 1.3/s) fits on a fresh wall');
ok($holdCovers->(3.9, walls => [wall(1, 4, attacks => 4)]), 'and with 4 attacks taken (its 11th hit breaks it, still blocked)');
ok(!$holdCovers->(3.9, walls => [wall(1, 4, attacks => 5)]), 'but not with 5: an attack would land mid-cast');
ok($holdCovers->(1, walls => [wall(1, 4, attacks => 5)]), 'a short cast still fits');
my %pool = (poolBase => 9860, meleeDamage => 750, skillDamage => 5000);
ok(!$holdCovers->(1, attackRate => 1, hits => 100,
	poolBase => 7000, meleeDamage => 1000, skillDamage => 6000),
	'two consecutive skill hits can exhaust a 10000-point wall during the cast and recovery');
ok(!$holdCovers->(3.9, %pool), 'a long cast cannot assume just one damaging skill');
ok(!$holdCovers->(3.9, %pool, walls => [wall(1, 4, attacks => 1, skillAttacks => 1)]), 'not after one Magnum Break already drained it');
ok(!$holdCovers->(1, %pool, walls => [wall(1, 4, attacks => 1, skillAttacks => 1)]), 'the next two skill hits could exhaust it');
ok($holdCovers->(.5, %pool), 'a fresh wall can still cover a short cast');
ok(!$holdCovers->(0, attackRate => 1, hits => 100, poolBase => 3500, meleeDamage => 6500),
	'one expected physical attack can exhaust the pool without a configured skill damage');
ok(!$holdCovers->(1, attackRate => 1, hits => 100, poolBase => 3500, meleeDamage => 3300, skillDamage => 100),
	'two physical attacks can exhaust the pool even when the known skill damage is smaller');
ok(!$holdCovers->(3.9, walls => [wall(1, 4, age => 45)]), 'nor a wall about to run out');
my $strip = $holder->holdStrip($holdState->(me => { x => 1, y => 7 }, threat => { x => 3, y => 7 }));
is_deeply([sort { $a <=> $b } map { $_->{y} } @$strip], [5 .. 9], 'a long wall yields five contiguous hold cells');
ok(!(grep { $_->{x} != 1 } @$strip), 'the strip stays on one face');
my $short = $holder->holdStrip($holdState->(me => { x => 1, y => 7 }, threat => { x => 3, y => 7 },
	footing => sub { $_[1] >= 6 && $_[1] <= 8 }));
is(scalar @$short, 3, 'a three-cell strip is usable');
is_deeply($holder->holdStrip($holdState->(me => { x => 1, y => 7 }, threat => { x => 3, y => 7 },
	footing => sub { $_[1] >= 7 && $_[1] <= 8 })), [], 'less than three cells uses the stationary fallback');
my %fixed = (holdStrip => $strip, me => { x => 1, y => 5 }, threat => { x => 3, y => 6 });
is($hold->(%fixed, hits => 60, walls => [wall(1, 5, age => 24.9, attacks => 29)]), undef,
	'hold waits for the same halfway threshold inside the strip');
is_action($hold->(%fixed, hits => 60, walls => [wall(1, 5, age => 25)]), 'wall', {x => 1, y => 6},
	'hold prepares a replacement inside the strip at half the duration');
is_action($hold->(%fixed, hits => 60, walls => [wall(1, 5, attacks => 30)]), 'wall', {x => 1, y => 6},
	'hold prepares the same replacement at half the hit budget');
is_action($hold->(%fixed, walls => [wall(1, 5, attacks => 9), wall(1, 4), wall(1, 6)]),
	'move', {x => 1, y => 6}, 'hold moves inward even with a live wall outside the strip');
is_action($hold->(%fixed, me => { x => 1, y => 9 }, walls => [wall(1, 9, attacks => 9), wall(1, 8), wall(1, 10)],
	threat => {x => 3, y => 8}), 'move', {x => 1, y => 8}, 'the far endpoint turns back into the same strip');
is_action($hold->(%fixed, me => { x => 3, y => 7 }, walls => [wall(1, 7)], threat => {x => 3, y => 8}),
	'move', {x => 1, y => 7}, 'after displacement it returns to a nearby confirmed wall in the strip');
ok(!$holdCovers->(1, %fixed, me => {x => 1, y => 4}, walls => [wall(1, 4)]), 'a wall outside the strip cannot authorize a guarded cast');
is_action(SafetyWall::Planner->new(pattern => 'hold', dist => 4)->decide($holdState->(%fixed,
	threat => {x => 8, y => 5}, walls => [])), 'wall', {x => 1, y => 5},
	'an engaged hold stays on its strip when the monster backs out of activation range');
my $pull = $holdState->(me => { x => 6, y => 2 }, walls => [], threat => { x => 6, y => 9 }, engaged => 0);
$pull->{holdStrip} = $holder->holdStrip($pull);
my $anchor = $holder->decide($pull);
is_action($anchor, 'move', $pull->{holdStrip}[0], 'before the fight it walks to the selected wall line');
ok(SafetyWall::Geometry::pinned($anchor, $pull->{threat}, \&hug_walkable), 'the anchor puts the wall behind the character');

my $strictHold = SafetyWall::Planner->new(pattern => 'hold', wallDistance => 1, dist => 14);
my %openHold = (me => { x => 3, y => 7 }, threat => { x => 4, y => 7 }, walls => []);
is($strictHold->decide($holdState->(%openHold)), undef, 'a restricted hold does not renew in open ground');
is_action($strictHold->decide($holdState->(%openHold, engaged => 0)), 'move', {x => 1, y => 5},
	'a restricted hold approaches the nearest eligible wall before the fight');
is_action($strictHold->decide($holdState->(walls => [], footing => sub { $_[1] == 4 })),
	'wall', {x => 1, y => 4}, 'wall distance allows stationary renewal even without a usable strip');
ok(!$strictHold->covers($holdState->(%openHold, walls => [wall(3, 7)]), 1), 'a wall outside the distance does not authorize a long lock');
my $twoAway = SafetyWall::Planner->new(pattern => 'hold', wallDistance => 2, dist => 14);
is_action($twoAway->decide($holdState->(%openHold, me => {x => 2, y => 7})), 'wall', {x => 2, y => 7},
	'wallDistance is the maximum distance from the map wall');

my $fixedHold = SafetyWall::Planner->new(pattern => 'hold', holdCells => 4, wallDistance => 1, holdAnchor => '1 9', dist => 14);
my $fixedState = $holdState->(me => {x => 1, y => 8}, threat => {x => 3, y => 8}, walls => [], engaged => 0);
$fixedState->{holdStrip} = $fixedHold->holdStrip($fixedState);
is_deeply($fixedState->{holdStrip}[0], {x => 1, y => 9}, 'the configured anchor overrides the nearer automatic cell');
is(scalar @{ $fixedState->{holdStrip} }, 4, 'holdCells caps the configured strip');
is_action($fixedHold->decide($fixedState), 'move', {x => 1, y => 9}, 'starts on the exact anchor even from another cell of the strip');
is_action($fixedHold->decide({ %$fixedState, engaged => 1, holdStrip => [$fixedState->{holdStrip}[0]] }),
	'wall', {x => 1, y => 9}, 'before reaching an explicit anchor, prepares its wall if combat starts nearby');
my $smallHold = SafetyWall::Planner->new(pattern => 'hold', holdCells => 1, holdAnchor => '1 9', wallDistance => 1, dist => 14);
is_deeply($smallHold->holdStrip($fixedState), [{x => 1, y => 9}], 'holdCells 1 locks the anchor to one cell');
my $invalidAnchor = SafetyWall::Planner->new(pattern => 'hold', holdAnchor => '3 7', wallDistance => 1, dist => 14);
is_deeply($invalidAnchor->holdStrip($fixedState), [], 'an anchor outside its wall distance is rejected');
is($invalidAnchor->decide({ %$fixedState, holdStrip => [] }), undef, 'an invalid explicit anchor never selects another wall');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', holdAnchor => '1,9') }, 'holdAnchor requires two space-separated coordinates');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', holdCells => 0) }, 'holdCells must be positive');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', wallDistance => -1) }, 'wallDistance cannot be negative');

done_testing;
