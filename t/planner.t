use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use SafetyWall::Planner;

my @MAP = (
	'############',
	'#~~~~~~~~~.#',
	'#~~~~~~~~~.#',
	'#~~~~~~~~~.#',
	'#..........#',
	'############',
);

sub tile {
	my ($x, $y) = @_;
	return '#' if $y < 0 || $y >= @MAP || $x < 0 || $x >= length $MAP[$y];
	return substr($MAP[$y], $x, 1);
}

sub wall {
	my ($x, $y, %over) = @_;
	return { x => $x, y => $y, level => 10, age => 0, attacks => 0, %over };
}

sub state_with {
	my (%over) = @_;
	return {
		me       => { x => 3, y => 1 },
		threat   => { x => 2, y => 2 },
		walls    => [wall(3, 1)],
		walkable => sub { return tile(@_) ne '#' },
		footing  => sub { return tile(@_) eq '~' },
		canCast  => 1,
		attackRate => 0.5,
		%over,
	};
}

my %planners = map { $_ => SafetyWall::Planner->new(pattern => $_) } qw(kite around);
my $kite = sub { return $planners{kite}->decide(state_with(@_)) };
my $around = sub { return $planners{around}->decide(state_with(@_)) };
my $is = sub {
	my ($action, $type, $where, $name) = @_;
	is($action && $action->{type}, $type, "$name: type");
	is_deeply($action && { x => $action->{x}, y => $action->{y} }, $where, "$name: cell") if $where;
};
# A ready wall next to the character, so the current one is only judged.
my $ready = wall(4, 1);

ok(!eval { SafetyWall::Planner->new(pattern => 'zigzag') }, 'an unknown pattern is refused');
ok(!eval { SafetyWall::Planner->new(pattern => '0') }, 'a numeric false value is still an invalid pattern');
is(SafetyWall::Planner->new->{pattern}, 'kite', 'kite is the default pattern');

# When to act
is($kite->(threat => undef), undef, 'no listed monster, nothing to do');
is($kite->(threat => { x => 3, y => 11 }), undef, 'a listed monster beyond distance leaves the walls alone');
$is->($kite->(threat => { x => 3, y => 10 }, walls => []), 'wall', { x => 3, y => 1 },
	'one within distance (9 by default) gets the first wall before the fight starts');
is(SafetyWall::Planner->new(dist => 2)->decide(state_with(threat => { x => 3, y => 4 }, walls => [])), undef, 'distance is honored');

# One wall ahead
is($kite->(), undef, 'a fresh wall does not get a replacement');
is($kite->(hits => 60, walls => [wall(3, 1, age => 24.9, attacks => 29)]), undef,
	'under half of both limits the replacement waits');
my $timeHalf = $kite->(hits => 60, walls => [wall(3, 1, age => 25)]);
$is->($timeHalf, 'wall', { x => 4, y => 1 }, 'half the duration is enough on its own');
like($timeHalf->{reason}, qr/ahead of time/, 'and says why');
$is->($kite->(hits => 60, walls => [wall(3, 1, attacks => 30)]), 'wall', { x => 4, y => 1 },
	'half the configured hit budget is enough on its own');
is($kite->(walls => [wall(3, 1, attacks => 5)]), undef, 'five hits are below half the default budget of 11');
is($kite->(walls => [wall(3, 1, age => 25), $ready]), undef, 'with one ready nothing more is cast');
is($kite->(walls => [wall(3, 1, age => 25)], canCast => 0), undef, 'no SP or gems: no wall ahead');
is($kite->(walls => [wall(3, 1, attacks => 6)], attackRate => 1, castSeconds => 3), undef,
	'a wall that would wear out during the cast keeps the character instead');
$is->($kite->(walls => [wall(3, 1, attacks => 6)], attackRate => 1, castSeconds => 1), 'wall', { x => 4, y => 1 },
	'a short cast still fits');

# Hits before moving on: the step's expected attacks plus spareHits (2)
is($kite->(walls => [wall(3, 1, attacks => 7), $ready]), undef, 'a wall with 4 hits left is kept (1 for the step + 2 + the last)');
$is->($kite->(walls => [wall(3, 1, attacks => 8), $ready]), 'move', { x => 4, y => 1 }, 'with 3 left the character steps onto the ready wall');
like($kite->(walls => [wall(3, 1, attacks => 8), $ready])->{reason}, qr/8 of 11 attacks/, 'and says why');
$is->($kite->(walls => [wall(3, 1, attacks => 8)]), 'wall', { x => 4, y => 1 }, 'with none ready one is cast now');
$is->($kite->(walls => [wall(3, 1, attacks => 1), $ready], hits => 4), 'move', undef, 'the configured hits win over the default');
is($kite->(walls => [wall(3, 1, attacks => 9), $ready], hits => 15), undef, 'a monster that often misses keeps the wall longer');
is(SafetyWall::Planner->new(spareHits => 0)->decide(state_with(walls => [wall(3, 1, attacks => 8), $ready])), undef, 'spareHits is honored');
$is->($kite->(walls => [wall(3, 1, attacks => 8), wall(4, 1, attacks => 8)], hits => 11),
	'wall', { x => 4, y => 2 }, 'a spent neighbor is no refuge, and its cell stays taken');

# The step reserve follows the current attack rate
is($kite->(walls => [wall(3, 1, attacks => 5), $ready], attackRate => 2), undef, 'at 2 attacks/s a wall with 6 left is kept (3 for the step + 2)');
$is->($kite->(walls => [wall(3, 1, attacks => 6), $ready], attackRate => 2), 'move', undef, 'one with 5 left is left');
is($kite->(walls => [wall(3, 1, attacks => 8), $ready], attackRate => 0), undef, 'with nothing attacking only spareHits are kept in reserve');
$is->($kite->(walls => [wall(3, 1, attacks => 4), $ready], attackRate => 3), 'move', undef, 'a swarm (3 attacks/s) wears a wall out after 4');

# A ready wall up to two cells away
$is->($around->(walls => [wall(3, 1, attacks => 8), wall(1, 1)]), 'move', { x => 1, y => 1 }, 'a ready wall two cells away is used');
$is->($around->(walls => [wall(3, 1, attacks => 8), wall(6, 1)]), 'wall', undef, 'one farther away is not');

# The gate on OpenKore's guarded skills: covers(state, lock seconds)
my $covers = sub { my $seconds = shift; return $planners{kite}->covers(state_with(@_), $seconds) };
ok($covers->(4, threat => undef), 'no listed monster: nothing to guard');
ok(!$covers->(4, threat => { x => 3, y => 11 }, walls => []), 'a listed monster out of reach still needs a wall: it walks up during a lock');
ok($covers->(4, threat => { x => 3, y => 11 }, walls => [wall(3, 1), $ready]), 'and a fresh wall covers it');
ok($covers->(4, walls => [wall(3, 1, attacks => 1), $ready], attackRate => 1.3), 'a boss alone (1.3/s) leaves room for a 4 s Water Ball on a fresh wall');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 1)], attackRate => 1.3, castSeconds => 2),
	'without a wall ready ahead the lock must also cover a Safety Wall cast');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 4), $ready], attackRate => 1.3), 'not once the wall is partly used');
ok($covers->(1, walls => [wall(3, 1, attacks => 4), $ready], attackRate => 1.3), 'which still covers a short cast');
ok(!$covers->(4, walls => [wall(3, 1), $ready], attackRate => 3), 'a swarm makes even a fresh wall too short for a volley');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 8), $ready]), 'a spent wall covers nothing');
ok(!$covers->(4, walls => [wall(3, 1, age => 41), $ready]), 'nor one that runs out during the lock and the step');
ok($covers->(4, walls => [wall(3, 1, age => 40), $ready]), 'one that outlasts them does');
ok(!$covers->(4, walls => [$ready]), 'nor a wall next to the character');
ok(!$covers->(4, walls => []), 'no wall: no lock');

# A stopped monster skill (Mammonite...) drains the wall's pool
$is->($kite->(walls => [wall(3, 1, attacks => 1, skillAttacks => 1), $ready]), 'move', { x => 4, y => 1 },
	'a wall that stopped a skill is left at once');
is($kite->(walls => [wall(3, 1, attacks => 1, skillAttacks => 1)]), undef,
	'without a replacement an early skill hit does not bypass the halfway gate');
$is->($kite->(walls => []), 'wall', { x => 3, y => 1 }, 'after the wall disappears a fresh wall goes underneath');
ok(!$planners{kite}->covers(state_with(walls => [wall(3, 1, skillAttacks => 1), $ready]), 1), 'and covers no lock');

# Time before moving on: the step plus secondsBeforeExpiry
$is->($kite->(walls => [wall(3, 1, age => 45), $ready]), 'move', undef, 'a wall with 5 s left is left');
like($kite->(walls => [wall(3, 1, age => 45)])->{reason}, qr/5 s left/, 'and says why');
is($kite->(walls => [wall(3, 1, age => 44), $ready]), undef, 'a wall with 6 s left is kept');
$is->(SafetyWall::Planner->new(expiryMargin => 8)->decide(state_with(walls => [wall(3, 1, age => 41), $ready])),
	'move', undef, 'secondsBeforeExpiry is honored');

# Patterns
is($around->(hits => 60, walls => [wall(3, 1, age => 24.9, attacks => 29)]), undef,
	'around waits for the same halfway threshold');
$is->($around->(hits => 60, walls => [wall(3, 1, attacks => 30)]), 'wall', { x => 2, y => 1 },
	'around: the next wall goes next to both me and the monster');
$is->($around->(me => { x => 5, y => 2 }, threat => { x => 5, y => 3 }, walls => [wall(5, 2, age => 25)]),
	'wall', { x => 4, y => 2 }, 'around: away from the map walls it still circles the monster');
my $closest = SafetyWall::Planner->new(pattern => 'around')->decide(state_with(me => { x => 5, y => 5 }, threat => { x => 5, y => 9 },
	walls => [wall(5, 5, age => 25)], walkable => sub { 1 }, footing => undef));
is(SafetyWall::Geometry::cellDistance($closest, { x => 5, y => 9 }), 2, 'around: with no cell next to the monster it takes the closest');
$is->($kite->(me => { x => 5, y => 5 }, threat => { x => 5, y => 6 }, walls => [wall(5, 5, age => 25)], walkable => sub { 1 }, footing => undef),
	'wall', { x => 4, y => 4 }, 'kite: away from the monster');

# Around water coverage
my $poolWater = sub { my ($x, $y) = @_; return $x >= 2 && $x <= 6 && $y >= 2 && $y <= 6 };
my %poolEdge = (me => {x => 2, y => 4}, threat => {x => 2, y => 3},
	walkable => sub { 1 }, footing => $poolWater, water => $poolWater);
$is->($around->(%poolEdge, walls => []), 'wall', {x => 2, y => 4},
	'water footing without the optional preference still casts underneath');
my $waterAround = SafetyWall::Planner->new(pattern => 'around', preferWater => 1);
my $aroundWater = sub { $waterAround->decide(state_with(%poolEdge, @_)) };
$is->($aroundWater->(walls => []), 'move', {x => 4, y => 4},
	'around moves toward fuller water coverage before the first wall');
is($aroundWater->(walls => [wall(2, 4, age => 24)]), undef,
	'better water does not move the halfway threshold forward');
$is->($aroundWater->(walls => [wall(2, 4, age => 25)]), 'wall', {x => 4, y => 4},
	'around places the replacement in deeper water even with shallower cells closer to the target');
$is->($aroundWater->(me => {x => 4, y => 4}, walls => []), 'wall', {x => 4, y => 4},
	'around casts underneath once the current cell has the best water coverage');
ok(!eval { SafetyWall::Planner->new(pattern => 'around', preferWater => 2) },
	'preferWater accepts a boolean value');

# Footing
$is->($kite->(me => { x => 6, y => 1 }, threat => { x => 6, y => 2 }, walls => []),
	'wall', { x => 6, y => 1 }, 'with no wall a bare standing cell gets one underneath');
$is->($kite->(me => { x => 10, y => 2 }, threat => { x => 10, y => 3 }, walls => []),
	'move', { x => 9, y => 1 }, 'a dry cell is no footing, so it walks to water first');
$is->($around->(me => { x => 5, y => 4 }, threat => { x => 5, y => 3 }, walls => [], footing => undef),
	'wall', { x => 5, y => 4 }, 'without a footing rule any walkable cell will do');
my $dryHere = sub { my ($x, $y) = @_; return tile($x, $y) eq '~' && !($x == 3 && $y == 1) };
is($kite->(footing => $dryHere), undef, 'a fresh wall without footing does not get a replacement early');
my $wetReplacement = $kite->(footing => $dryHere, walls => [wall(3, 1, age => 25)]);
$is->($wetReplacement, 'wall', { x => 4, y => 1 }, 'a wall on a dry cell gets a successor with footing');
like($wetReplacement->{reason}, qr/with footing/, 'and says why');
$is->($kite->(footing => $dryHere, walls => [wall(3, 1), $ready]), 'move', { x => 4, y => 1 }, 'and the character moves onto it');
my $boxed = sub { my ($x, $y) = @_; return ($x == 3 && $y == 1) || tile($x, $y) eq '.' };
$is->($kite->(walls => [wall(3, 1, attacks => 8)], footing => $boxed), 'wall', undef,
	'for a spent wall with no neighbor meeting every rule a looser one is used rather than none');
is($kite->(footing => $boxed, walls => [wall(3, 1, age => 25)]), undef, 'ahead of time only a cell with footing will do');

# Wall hug: the longest map wall on the left, a short one on the right
# behind a pillar, and a lone candelabra in the middle.
my @HUG = (
	'##############',
	'#............#',
	'#............#',
	'#..........###',
	'#..........###',
	'#.....#....###',
	'#..........###',
	'#............#',
	'#............#',
	'#............#',
	'#............#',
	'#............#',
	'#............#',
	'#............#',
	'#............#',
	'##############',
);
my $hugWalkable = sub { my ($x, $y) = @_; return $y >= 0 && $y < @HUG && $x >= 0 && $x < length $HUG[$y] && substr($HUG[$y], $x, 1) eq '.' };
my $hugger = SafetyWall::Planner->new(pattern => 'around', wallHug => 1, dist => 14);
my $hugState = sub {
	return state_with(me => { x => 1, y => 4 }, threat => { x => 2, y => 4 }, walls => [wall(1, 4)],
		walkable => $hugWalkable, footing => undef, map => 'hug', @_);
};
my $hug = sub { return $hugger->decide($hugState->(@_)) };
$is->($hug->(walls => [wall(1, 4, age => 25)]), 'wall', { x => 1, y => 3 }, 'wall hug: the next wall goes along the map wall, next to the boss');
is($hug->(walls => [wall(1, 4), wall(1, 5)]), undef, 'with one ready: nothing to do');
$is->($hug->(walls => [wall(1, 4, attacks => 8), wall(1, 5)]), 'move', { x => 1, y => 5 }, 'and steps along the map wall');
is($hug->(walls => [wall(1, 4), wall(1, 3)], threat => { x => 3, y => 3 }), undef, 'the boss moving in front changes nothing');
ok($hugger->covers($hugState->(walls => [wall(1, 4), wall(1, 3)]), 1), 'and long locks go on');
is($hug->(walls => [wall(1, 4), wall(1, 3)], threat => { x => 1, y => 5 }), undef, 'with the boss on the wall line it stays');
ok(!$hugger->covers($hugState->(walls => [wall(1, 4), wall(1, 3)], threat => { x => 1, y => 5 }), 1), 'but no long lock starts');
$is->($hug->(me => { x => 8, y => 5 }, threat => { x => 9, y => 6 }, walls => []), 'move', undef, 'in the open it first walks to a wall line');
is($hug->(me => { x => 8, y => 5 }, threat => { x => 9, y => 6 }, walls => [])->{x}, 1, 'the longest one, not the nearer short one or the candelabra');
$is->($hug->(me => { x => 1, y => 6 }, walls => [], threat => { x => 5, y => 6 }), 'wall', { x => 1, y => 6 }, 'on a wall line the first wall goes underneath');
ok(!SafetyWall::Planner->new(wallHug => 1)->_canStand($hugState->(), { x => 5, y => 4 }), 'a cell behind the candelabra is no wall line');
ok(!SafetyWall::Planner->new(wallHug => 1)->_canStand($hugState->(), { x => 1, y => 1 }), 'nor a corner, where a wall blocks the front');

# The pull: walls first, then OpenKore may leave them until the boss is engaged
my $far = { x => 12, y => 8 };
is($hug->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7), wall(1, 8)], engaged => 0), undef, 'unengaged: OpenKore may walk off the walls to pull');
$is->($hug->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7), wall(1, 8)], engaged => 1), 'move', { x => 1, y => 7 },
	'once engaged the character goes back onto its nearest wall');
ok($hugger->wallsReady($hugState->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7)])), 'a sound wall nearby lets OpenKore pick the boss');
ok(!$hugger->wallsReady($hugState->(me => { x => 5, y => 8 }, threat => $far, walls => [])), 'no wall does not');
ok(!$hugger->wallsReady($hugState->(me => { x => 5, y => 8 }, threat => $far, walls => [wall(1, 7, attacks => 9)])), 'nor a spent one');
ok(!$hugger->wallsReady($hugState->(me => { x => 5, y => 8 }, threat => { x => 14, y => 8 }, walls => [wall(1, 7)], engaged => 0)),
	'unengaged, walls beyond pull reach (12) do not count: the boss wanders off meanwhile');
ok($hug->(me => { x => 2, y => 1 }, threat => { x => 6, y => 14 }, walls => [wall(2, 1)], engaged => 0),
	'so the character heads for a wall line within reach');
ok(SafetyWall::Geometry::cellDistance($hug->(me => { x => 2, y => 1 }, threat => { x => 6, y => 14 }, walls => [wall(2, 1)], engaged => 0),
	{ x => 6, y => 14 }) <= 12, 'which is within 12 cells of the boss');

# Without a suitable strip, hold keeps one cell and recasts in place.
my $holder = SafetyWall::Planner->new(pattern => 'hold', wallHug => 1, dist => 14);
my $holdState = sub { return $hugState->(attackRate => 1.3, @_) };
my $hold = sub { return $holder->decide($holdState->(@_)) };
is($hold->(walls => [wall(1, 4, attacks => 9)]), undef, 'hold: a worn wall is kept, with nothing cast ahead');
$is->($hold->(walls => []), 'wall', { x => 1, y => 4 }, 'once it breaks the new wall goes on the same cell');
$is->($hold->(walls => [], threat => { x => 1, y => 5 }), 'wall', { x => 1, y => 4 }, 'even with the boss along the line: moving would not help');
my $holdCovers = sub { my $seconds = shift; return $holder->covers($holdState->(@_), $seconds) };
ok($holdCovers->(3.9), 'Storm Gust (3.9 s + 1 s after it, 7 attacks at 1.3/s) fits on a fresh wall');
ok($holdCovers->(3.9, walls => [wall(1, 4, attacks => 4)]), 'and with 4 attacks taken (its 11th hit breaks it, still blocked)');
ok(!$holdCovers->(3.9, walls => [wall(1, 4, attacks => 5)]), 'but not with 5: an attack would land mid-cast');
ok($holdCovers->(1, walls => [wall(1, 4, attacks => 5)]), 'a short cast still fits');
my %pool = (poolBase => 9860, meleeDamage => 750, skillDamage => 5000);
ok($holdCovers->(3.9, %pool), 'the damage pool takes those attacks and a Magnum Break');
ok(!$holdCovers->(3.9, %pool, walls => [wall(1, 4, attacks => 1, skillAttacks => 1)]), 'not after one Magnum Break already drained it');
ok($holdCovers->(1, %pool, walls => [wall(1, 4, attacks => 1, skillAttacks => 1)]), 'which still leaves room for a short cast');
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
$is->($hold->(%fixed, hits => 60, walls => [wall(1, 5, age => 25)]), 'wall', {x => 1, y => 6},
	'hold prepares a replacement inside the strip at half the duration');
$is->($hold->(%fixed, hits => 60, walls => [wall(1, 5, attacks => 30)]), 'wall', {x => 1, y => 6},
	'hold prepares the same replacement at half the hit budget');
$is->($hold->(%fixed, walls => [wall(1, 5, attacks => 9), wall(1, 4), wall(1, 6)]),
	'move', {x => 1, y => 6}, 'hold moves inward even with a live wall outside the strip');
$is->($hold->(%fixed, me => { x => 1, y => 9 }, walls => [wall(1, 9, attacks => 9), wall(1, 8), wall(1, 10)],
	threat => {x => 3, y => 8}), 'move', {x => 1, y => 8}, 'the far endpoint turns back into the same strip');
$is->($hold->(%fixed, me => { x => 3, y => 7 }, walls => [wall(1, 7)], threat => {x => 3, y => 8}),
	'move', {x => 1, y => 7}, 'after displacement it returns to a nearby confirmed wall in the strip');
ok(!$holdCovers->(1, %fixed, me => {x => 1, y => 4}, walls => [wall(1, 4)]), 'a wall outside the strip cannot authorize a guarded cast');
$is->(SafetyWall::Planner->new(pattern => 'hold', dist => 4)->decide($holdState->(%fixed,
	threat => {x => 8, y => 5}, walls => [])), 'wall', {x => 1, y => 5},
	'an engaged hold stays on its strip when the monster backs out of activation range');
my $pull = $holdState->(me => { x => 6, y => 2 }, walls => [], threat => { x => 6, y => 9 }, engaged => 0);
$pull->{holdStrip} = $holder->holdStrip($pull);
my $anchor = $holder->decide($pull);
$is->($anchor, 'move', $pull->{holdStrip}[0], 'before the fight it walks to the selected wall line');
ok(SafetyWall::Geometry::pinned($anchor, $pull->{threat}, $hugWalkable), 'the anchor puts the wall behind the character');

my $strictHold = SafetyWall::Planner->new(pattern => 'hold', wallDistance => 1, dist => 14);
my %openHold = (me => { x => 3, y => 7 }, threat => { x => 4, y => 7 }, walls => []);
is($strictHold->decide($holdState->(%openHold)), undef, 'a restricted hold does not renew in open ground');
$is->($strictHold->decide($holdState->(%openHold, engaged => 0)), 'move', {x => 1, y => 5},
	'a restricted hold approaches the nearest eligible wall before the fight');
$is->($strictHold->decide($holdState->(walls => [], footing => sub { $_[1] == 4 })),
	'wall', {x => 1, y => 4}, 'wall distance allows stationary renewal even without a usable strip');
ok(!$strictHold->covers($holdState->(%openHold, walls => [wall(3, 7)]), 1), 'a wall outside the distance does not authorize a long lock');
my $twoAway = SafetyWall::Planner->new(pattern => 'hold', wallDistance => 2, dist => 14);
$is->($twoAway->decide($holdState->(%openHold, me => {x => 2, y => 7})), 'wall', {x => 2, y => 7},
	'wallDistance is the maximum distance from the map wall');

my $fixedHold = SafetyWall::Planner->new(pattern => 'hold', holdCells => 4, wallDistance => 1, holdAnchor => '1 9', dist => 14);
my $fixedState = $holdState->(me => {x => 1, y => 8}, threat => {x => 3, y => 8}, walls => [], engaged => 0);
$fixedState->{holdStrip} = $fixedHold->holdStrip($fixedState);
is_deeply($fixedState->{holdStrip}[0], {x => 1, y => 9}, 'the configured anchor overrides the nearer automatic cell');
is(scalar @{ $fixedState->{holdStrip} }, 4, 'holdCells caps the configured strip');
$is->($fixedHold->decide($fixedState), 'move', {x => 1, y => 9}, 'starts on the exact anchor even from another cell of the strip');
$is->($fixedHold->decide({ %$fixedState, engaged => 1, holdStrip => [$fixedState->{holdStrip}[0]] }),
	'wall', {x => 1, y => 9}, 'before reaching an explicit anchor, prepares its wall if combat starts nearby');
my $smallHold = SafetyWall::Planner->new(pattern => 'hold', holdCells => 1, holdAnchor => '1 9', wallDistance => 1, dist => 14);
is_deeply($smallHold->holdStrip($fixedState), [{x => 1, y => 9}], 'holdCells 1 locks the anchor to one cell');
my $invalidAnchor = SafetyWall::Planner->new(pattern => 'hold', holdAnchor => '3 7', wallDistance => 1, dist => 14);
is_deeply($invalidAnchor->holdStrip($fixedState), [], 'an anchor outside its wall distance is rejected');
is($invalidAnchor->decide({ %$fixedState, holdStrip => [] }), undef, 'an invalid explicit anchor never selects another wall');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', holdAnchor => '1,9') }, 'holdAnchor requires two space-separated coordinates');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', holdCells => 0) }, 'holdCells must be positive');
ok(!eval { SafetyWall::Planner->new(pattern => 'hold', wallDistance => -1) }, 'wallDistance cannot be negative');

# Cannot cast
is($kite->(walls => [wall(3, 1, attacks => 8)], canCast => 0), undef, 'no SP or gems: no wall');
$is->($kite->(walls => [wall(3, 1, attacks => 8), $ready], canCast => 0), 'move', { x => 4, y => 1 }, 'but a wall already up is still used');
is($kite->(walls => [wall(4, 1)], threat => { x => 4, y => 1 }, canCast => 0), undef, 'a wall under the monster is not stepped onto');

done_testing;
