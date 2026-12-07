use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall state_with tile is_action hug_state);

my $kitePlanner = SafetyWall::Planner->new(pattern => 'kite');
my $aroundPlanner = SafetyWall::Planner->new(pattern => 'around');
my $kite = sub { return $kitePlanner->decide(state_with(@_)) };
my $around = sub { return $aroundPlanner->decide(state_with(@_)) };
my $ready = wall(4, 1);

# A ready wall up to two cells away
is_action($around->(walls => [wall(3, 1, attacks => 8), wall(1, 1)]), 'move', { x => 1, y => 1 }, 'a ready wall two cells away is used');
is_action($around->(walls => [wall(3, 1, attacks => 8), wall(6, 1)]), 'wall', undef, 'one farther away is not');

my %open = (me => { x => 5, y => 5 }, threat => { x => 5, y => 9 }, walkable => sub { 1 }, footing => undef);
is_action($around->(%open, walls => [wall(5, 5, attacks => 8), wall(7, 5), wall(6, 5)]),
	'move', { x => 6, y => 5 }, 'the closest eligible replacement wins regardless of input order');
is_action($around->(%open, walls => [wall(5, 5, attacks => 8), wall(4, 5), wall(6, 5)]),
	'move', { x => 4, y => 5 }, 'equidistant replacements preserve their input order');
is_action($around->(%open, walls => [wall(5, 5, attacks => 8), wall(4, 5, attacks => 8), wall(7, 5)]),
	'move', { x => 7, y => 5 }, 'a nearer spent wall does not hide an eligible replacement');
is_action($around->(%open, attackRate => 8, hits => 11,
	walls => [wall(5, 5, attacks => 8), wall(4, 5)]),
	'move', { x => 4, y => 5 }, 'an untouched replacement is usable during an incoming burst');
is_action($around->(%open, attackRate => 8, hits => 11,
	walls => [wall(5, 5, attacks => 8), wall(4, 5, inherited => 1), wall(7, 5)]),
	'move', { x => 7, y => 5 }, 'an inherited wall keeps conservative treatment when its previous hits are unknown');

# Patterns
is($around->(hits => 60, walls => [wall(3, 1, age => 24.9, attacks => 29)]), undef,
	'around waits for the same halfway threshold');
is_action($around->(hits => 60, walls => [wall(3, 1, attacks => 30)]), 'wall', { x => 2, y => 1 },
	'around: the next wall goes next to both me and the monster');
is_action($around->(me => { x => 5, y => 2 }, threat => { x => 5, y => 3 }, walls => [wall(5, 2, age => 25)]),
	'wall', { x => 4, y => 2 }, 'around: away from the map walls it still circles the monster');
my $closest = SafetyWall::Planner->new(pattern => 'around')->decide(state_with(me => { x => 5, y => 5 }, threat => { x => 5, y => 9 },
	walls => [wall(5, 5, age => 25)], walkable => sub { 1 }, footing => undef));
is(SafetyWall::Geometry::cellDistance($closest, { x => 5, y => 9 }), 2, 'around: with no cell next to the monster it takes the closest');
is_action($kite->(me => { x => 5, y => 5 }, threat => { x => 5, y => 6 }, walls => [wall(5, 5, age => 25)], walkable => sub { 1 }, footing => undef),
	'wall', { x => 4, y => 4 }, 'kite: away from the monster');

# Around water coverage
my $poolWater = sub { my ($x, $y) = @_; return $x >= 2 && $x <= 6 && $y >= 2 && $y <= 6 };
my %poolEdge = (me => {x => 2, y => 4}, threat => {x => 2, y => 3},
	walkable => sub { 1 }, footing => $poolWater, water => $poolWater);
is_action($around->(%poolEdge, walls => []), 'wall', {x => 2, y => 4},
	'water footing without the optional preference still casts underneath');
my $waterAround = SafetyWall::Planner->new(pattern => 'around', preferWater => 1);
my $aroundWater = sub { $waterAround->decide(state_with(%poolEdge, @_)) };
is_action($aroundWater->(walls => []), 'move', {x => 4, y => 4},
	'around moves toward fuller water coverage before the first wall');
is($aroundWater->(walls => [wall(2, 4, age => 24)]), undef,
	'better water does not move the halfway threshold forward');
is_action($aroundWater->(walls => [wall(2, 4, age => 25)]), 'wall', {x => 4, y => 4},
	'around places the replacement in deeper water even with shallower cells closer to the target');
is_action($aroundWater->(me => {x => 4, y => 4}, walls => []), 'wall', {x => 4, y => 4},
	'around casts underneath once the current cell has the best water coverage');
ok(!eval { SafetyWall::Planner->new(pattern => 'around', preferWater => 2) },
	'preferWater accepts a boolean value');

# Footing
is_action($kite->(me => { x => 6, y => 1 }, threat => { x => 6, y => 2 }, walls => []),
	'wall', { x => 6, y => 1 }, 'with no wall a bare standing cell gets one underneath');
is_action($kite->(me => { x => 10, y => 2 }, threat => { x => 10, y => 3 }, walls => []),
	'move', { x => 9, y => 1 }, 'a dry cell is no footing, so it walks to water first');
is_action($around->(me => { x => 5, y => 4 }, threat => { x => 5, y => 3 }, walls => [], footing => undef),
	'wall', { x => 5, y => 4 }, 'without a footing rule any walkable cell will do');
my $dryHere = sub { my ($x, $y) = @_; return tile($x, $y) eq '~' && !($x == 3 && $y == 1) };
is($kite->(footing => $dryHere), undef, 'a fresh wall without footing does not get a replacement early');
my $afterWaterFailure = $aroundWater->(me => { x => 2, y => 4 }, waterConcern => 1,
	footing => undef, water => sub { $poolWater->(@_) && !($_[0] == 2 && $_[1] == 4) },
	walls => [wall(2, 4, age => 2)]);
is_action($afterWaterFailure, 'wall', { x => 4, y => 4 },
	'a cell with repeated failures can get an early wet replacement');
my $wetReplacement = $kite->(footing => $dryHere, walls => [wall(3, 1, age => 25)]);
is_action($wetReplacement, 'wall', { x => 4, y => 1 }, 'a wall on a dry cell gets a successor with footing');
like($wetReplacement->{reason}, qr/with footing/, 'and says why');
is_action($kite->(footing => $dryHere, walls => [wall(3, 1), $ready]), 'move', { x => 4, y => 1 }, 'and the character moves onto it');
my $boxed = sub { my ($x, $y) = @_; return ($x == 3 && $y == 1) || tile($x, $y) eq '.' };
is_action($kite->(walls => [wall(3, 1, attacks => 8)], footing => $boxed), 'wall', undef,
	'for a spent wall with no neighbor meeting every rule a looser one is used rather than none');
is($kite->(footing => $boxed, walls => [wall(3, 1, age => 25)]), undef, 'ahead of time only a cell with footing will do');

# Wall hug and the initial pull
my $hugger = SafetyWall::Planner->new(pattern => 'around', wallHug => 1, dist => 14);
my $hug = sub { return $hugger->decide(hug_state(@_)) };
is_action($hug->(walls => [wall(1, 4, age => 25)]), 'wall', { x => 1, y => 3 }, 'wall hug: the next wall goes along the map wall, next to the boss');
is($hug->(walls => [wall(1, 4), wall(1, 5)]), undef, 'with one ready: nothing to do');
is_action($hug->(walls => [wall(1, 4, attacks => 8), wall(1, 5)]), 'move', { x => 1, y => 5 }, 'and steps along the map wall');
is($hug->(walls => [wall(1, 4), wall(1, 3)], threat => { x => 3, y => 3 }), undef, 'the boss moving in front changes nothing');
ok($hugger->covers(hug_state(walls => [wall(1, 4), wall(1, 3)]), 1), 'and long locks go on');
is($hug->(walls => [wall(1, 4), wall(1, 3)], threat => { x => 1, y => 5 }), undef, 'with the boss on the wall line it stays');
ok(!$hugger->covers(hug_state(walls => [wall(1, 4), wall(1, 3)], threat => { x => 1, y => 5 }), 1), 'but no long lock starts');
is_action($hug->(me => { x => 8, y => 5 }, threat => { x => 9, y => 6 }, walls => []), 'move', undef, 'in the open it first walks to a wall line');
is($hug->(me => { x => 8, y => 5 }, threat => { x => 9, y => 6 }, walls => [])->{x}, 1, 'the longest one, not the nearer short one or the candelabra');
is_action($hug->(me => { x => 1, y => 6 }, walls => [], threat => { x => 5, y => 6 }), 'wall', { x => 1, y => 6 }, 'on a wall line the first wall goes underneath');
ok(!SafetyWall::Planner->new(wallHug => 1)->wallsReady(hug_state(me => {x => 5, y => 4}, walls => [wall(5, 4)])), 'a cell behind the candelabra is no wall line');
ok(!SafetyWall::Planner->new(wallHug => 1)->wallsReady(hug_state(me => {x => 1, y => 1}, walls => [wall(1, 1)])), 'nor a corner, where a wall blocks the front');

# The pull: walls first, then OpenKore may leave them until the boss is engaged
my $far = { x => 12, y => 8 };
is($hug->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7), wall(1, 8)], engaged => 0), undef, 'unengaged: OpenKore may walk off the walls to pull');
is_action($hug->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7), wall(1, 8)], engaged => 1), 'move', { x => 1, y => 7 },
	'once engaged the character goes back onto its nearest wall');
ok($hugger->wallsReady(hug_state(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7)])), 'a sound wall nearby lets OpenKore pick the boss');
ok(!$hugger->wallsReady(hug_state(me => { x => 5, y => 8 }, threat => $far, walls => [])), 'no wall does not');
ok(!$hugger->wallsReady(hug_state(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7, attacks => 9)])), 'nor a spent one');
ok(!$hugger->wallsReady(hug_state(me => { x => 5, y => 8 }, threat => { x => 14, y => 8 }, walls => [wall(1, 7)], engaged => 0)),
	'unengaged, walls beyond pull reach (12) do not count: the boss wanders off meanwhile');
ok($hug->(me => { x => 2, y => 1 }, threat => { x => 6, y => 14 }, walls => [wall(2, 1)], engaged => 0),
	'so the character heads for a wall line within reach');
ok(SafetyWall::Geometry::cellDistance($hug->(me => { x => 2, y => 1 }, threat => { x => 6, y => 14 }, walls => [wall(2, 1)], engaged => 0),
	{ x => 6, y => 14 }) <= 12, 'which is within 12 cells of the boss');

done_testing;
