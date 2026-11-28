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

ok(!eval { SafetyWall::Planner->new(pattern => 'zigzag') }, 'an unknown pattern is refused');
is(SafetyWall::Planner->new->{pattern}, 'kite', 'kite is the default pattern');

# When to act
is($kite->(threat => undef), undef, 'no listed monster, nothing to do');
is($kite->(threat => { x => 3, y => 4 }), undef, 'a listed monster beyond distance leaves the walls alone');
is($kite->(walls => [wall(3, 1, attacks => 8)]), undef, 'a wall below its hits is kept');

# Hits before moving on
$is->($kite->(walls => [wall(3, 1, attacks => 9)]),
	'wall', { x => 4, y => 1 }, 'without hits the move comes at level - 1 attacks, on the kite cell away from the monster');
like($kite->(walls => [wall(3, 1, attacks => 9)])->{reason}, qr/9 attacks/, 'and says why');
$is->($kite->(walls => [wall(3, 1, attacks => 4)], hits => 4),
	'wall', { x => 4, y => 1 }, 'the configured hits win over the default');
is($kite->(walls => [wall(3, 1, attacks => 9)], hits => 15), undef, 'a monster that often misses keeps the wall longer');
$is->($kite->(walls => [wall(3, 1, attacks => 9), wall(4, 1)]),
	'move', { x => 4, y => 1 }, 'with the new wall up the character steps onto it');
$is->($kite->(walls => [wall(3, 1, attacks => 9), wall(4, 1, attacks => 9)], hits => 9),
	'wall', { x => 2, y => 1 }, 'a spent neighbor is no refuge, and its cell stays taken');

# Time before moving on
$is->($kite->(walls => [wall(3, 1, age => 46)]), 'wall', { x => 4, y => 1 }, 'a wall with 4 s left gets a successor');
like($kite->(walls => [wall(3, 1, age => 46)])->{reason}, qr/4 s left/, 'and says why');
is($kite->(walls => [wall(3, 1, age => 45)]), undef, 'a wall with 5 s left is kept');
$is->(SafetyWall::Planner->new(expiryMargin => 8)->decide(state_with(walls => [wall(3, 1, age => 42)])),
	'wall', undef, 'secondsBeforeExpiry is honored');

# Patterns
$is->($around->(walls => [wall(3, 1, attacks => 9)]),
	'wall', { x => 2, y => 1 }, 'around: the new wall goes next to both me and the monster');
$is->($around->(me => { x => 5, y => 2 }, threat => { x => 5, y => 3 }, walls => [wall(5, 2, attacks => 9)]),
	'wall', { x => 4, y => 2 }, 'around: away from the map walls it still circles the monster');
$is->($kite->(me => { x => 6, y => 1 }, threat => { x => 6, y => 2 }, walls => []),
	'wall', { x => 6, y => 1 }, 'with no wall a bare standing cell gets one underneath');
$is->($kite->(me => { x => 10, y => 2 }, threat => { x => 10, y => 3 }, walls => []),
	'move', { x => 9, y => 1 }, 'kite: a dry wall cell is no footing, so it walks to the water one');
$is->($around->(me => { x => 5, y => 2 }, threat => { x => 5, y => 3 }, walls => []),
	'wall', { x => 5, y => 2 }, 'around: any water cell will do');
$is->($around->(me => { x => 5, y => 4 }, threat => { x => 5, y => 3 }, walls => [], footing => undef),
	'wall', { x => 5, y => 4 }, 'without a footing rule any walkable cell will do');

$is->($kite->(me => { x => 5, y => 2 }, threat => { x => 5, y => 3 }, walls => []),
	'wall', { x => 5, y => 2 }, 'kite: in open water the first wall goes down where it stands');
$is->($kite->(me => { x => 3, y => 2 }, threat => { x => 3, y => 3 }, walls => [wall(3, 2, attacks => 9)]),
	'wall', { x => 2, y => 1 }, 'kite: the next wall prefers a cell on the map wall');
$is->($kite->(me => { x => 5, y => 5 }, threat => { x => 5, y => 6 }, walls => [wall(5, 5, attacks => 9)],
		walkable => sub { 1 }, footing => undef),
	'wall', { x => 4, y => 4 }, 'kite: with no map wall around it goes away from the monster');

# Footing the server refused
my $dryHere = sub { my ($x, $y) = @_; return tile($x, $y) eq '~' && !($x == 3 && $y == 1) };
$is->($kite->(footing => $dryHere), 'wall', { x => 4, y => 1 }, 'a wall on a dry cell gets a successor with footing');
like($kite->(footing => $dryHere)->{reason}, qr/no footing/, 'and says why');
$is->($kite->(footing => $dryHere, walls => [wall(3, 1), wall(4, 1)]), 'move', { x => 4, y => 1 }, 'and the character moves onto it');

# Cannot cast
is($kite->(walls => [wall(3, 1, attacks => 9)], canCast => 0), undef, 'no SP or gems: no wall');
$is->($kite->(walls => [wall(3, 1, attacks => 9), wall(4, 1)], canCast => 0),
	'move', { x => 4, y => 1 }, 'but a wall already up is still used');
is($kite->(walls => [wall(4, 1)], threat => { x => 4, y => 1 }, canCast => 0), undef, 'a wall under the monster is not stepped onto');

done_testing;
