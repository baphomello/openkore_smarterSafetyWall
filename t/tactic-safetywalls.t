use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use MvpTactician::Tactic::SafetyWalls;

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

sub swamp_around {
	my ($x, $y) = @_;
	return [ map { my $dx = $_; map { { x => $x + $dx, y => $y + $_ } } -2 .. 2 } -2 .. 2 ];
}

sub skills {
	my (%cooling) = @_;
	my %skills = (
		MG_SAFETYWALL => { level => 10, sp => 40 },
		WZ_QUAGMIRE   => { level => 5, sp => 25 },
		WZ_VERMILION  => { level => 10, sp => 96 },
		WZ_WATERBALL  => { level => 5, sp => 25 },
	);
	$skills{$_}{coolingDown} = 1 for keys %cooling;
	return \%skills;
}

sub state_with {
	my (%over) = @_;
	return {
		me       => { x => 3, y => 1, hp => 5000, sp => 500 },
		boss     => { id => 'boss', x => 3, y => 4 },
		myWalls  => [{ x => 3, y => 1, age => 0 }],
		mySwamps => swamp_around(3, 1),
		eggs     => [],
		adds     => [],
		gems     => 10,
		postDelay => 0,
		skills   => skills(),
		walkable => sub { return tile(@_) ne '#' },
		water    => sub { return tile(@_) eq '~' },
		%over,
	};
}

my %tactics = map { $_ => MvpTactician::Tactic::SafetyWalls->new(pattern => $_) } qw(kite around);
my $decide = sub { return $tactics{kite}->decide(state_with(@_)) };
my $around = sub { return $tactics{around}->decide(state_with(@_)) };
my $is = sub {
	my ($action, $type, $skill, $where, $name) = @_;
	is($action && $action->{type}, $type, "$name: type");
	is($action && $action->{skill}, $skill, "$name: skill");
	is_deeply($action && { map { $_ => $action->{$_} } keys %$where }, $where, "$name: target") if $where;
};

ok(!eval { MvpTactician::Tactic::SafetyWalls->new(pattern => 'zigzag') }, 'unknown pattern is refused');
is(MvpTactician::Tactic::SafetyWalls->new->{pattern}, 'kite', 'kite is the default pattern');
is($decide->(boss => undef), undef, 'no boss, no action');

# Standing
$is->($decide->(me => { x => 10, y => 2, sp => 500 }, myWalls => []),
	'move', undef, { x => 9, y => 1 }, 'kite: a dry wall cell is no footing, so it walks to the water one');
$is->($decide->(me => { x => 6, y => 1, sp => 500 }, myWalls => []),
	'skill_ground', 'MG_SAFETYWALL', { x => 6, y => 1 }, 'kite: on a bare wall cell casts a wall underneath');
$is->($decide->(me => { x => 10, y => 4, sp => 500 }, myWalls => [], walkable => sub { 1 }, water => sub { 0 }),
	'skill_ground', 'MG_SAFETYWALL', { x => 10, y => 4 }, 'with no standing cell in reach it walls where it stands');
$is->($around->(me => { x => 5, y => 2, sp => 500 }, myWalls => []),
	'skill_ground', 'MG_SAFETYWALL', { x => 5, y => 2 }, 'around: any water cell will do, no map wall needed');
$is->($around->(me => { x => 5, y => 4, sp => 500 }, myWalls => []),
	'move', undef, { x => 4, y => 3 }, 'around: a dry cell walks to the nearest water');

# Spare wall
$is->($decide->(boss => { id => 'boss', x => 2, y => 2 }),
	'skill_ground', 'MG_SAFETYWALL', { x => 4, y => 1 }, 'kite: the spare goes on the wall cell farthest from the boss');
$is->($around->(boss => { id => 'boss', x => 2, y => 2 }),
	'skill_ground', 'MG_SAFETYWALL', { x => 2, y => 1 }, 'around: the spare goes next to both the boss and me');
$is->($around->(me => { x => 5, y => 2, sp => 500 }, myWalls => [{ x => 5, y => 2, age => 0 }], boss => { id => 'boss', x => 5, y => 3 },
		mySwamps => swamp_around(5, 2)),
	'skill_ground', 'MG_SAFETYWALL', { x => 4, y => 2 }, 'around: away from the map wall it still circles the boss');
$is->($decide->(boss => { id => 'boss', x => 3, y => 3 }),
	'skill_ground', 'MG_SAFETYWALL', undef, 'boss two cells away already counts as danger');
$is->($decide->(boss => { id => 'boss', x => 3, y => 6 }),
	'skill_target', 'WZ_WATERBALL', undef, 'boss beyond danger range leaves no spare');
$is->($decide->(boss => { id => 'boss', x => 3, y => 8 }, adds => [{ x => 2, y => 2 }]),
	'skill_ground', 'MG_SAFETYWALL', undef, 'an adjacent add is danger too');
$is->($decide->(boss => { id => 'boss', x => 2, y => 2 }, myWalls => [{ x => 3, y => 1, age => 0 }, { x => 4, y => 1, age => 49 }]),
	'skill_ground', 'MG_SAFETYWALL', { x => 2, y => 1 }, 'an expiring spare does not count, and its cell stays taken');

# Stepping
$is->($decide->(myWalls => [{ x => 4, y => 1, age => 0 }], boss => { id => 'boss', x => 2, y => 2 }),
	'move', undef, { x => 4, y => 1 }, 'broken wall steps onto the spare');
$is->($decide->(myWalls => [{ x => 3, y => 1, age => 47 }, { x => 4, y => 1, age => 10 }], boss => { id => 'boss', x => 2, y => 2 }),
	'move', undef, { x => 4, y => 1 }, 'a wall about to expire is left before it does');
$is->($decide->(myWalls => [{ x => 3, y => 1, age => 45 }, { x => 4, y => 1, age => 0 }], boss => { id => 'boss', x => 2, y => 2 }),
	'skill_target', 'WZ_WATERBALL', undef, 'a wall with more than the margin left is kept');
$is->($decide->(myWalls => [{ x => 4, y => 1, age => 0 }], boss => { id => 'boss', x => 4, y => 1 }),
	'skill_ground', 'MG_SAFETYWALL', { x => 3, y => 1 }, 'spare under the boss is ignored');

# Footing the server refused
my $dryHere = sub { my ($x, $y) = @_; return tile($x, $y) eq '~' && !($x == 3 && $y == 1) };
$is->($decide->(water => $dryHere),
	'skill_ground', 'MG_SAFETYWALL', { x => 2, y => 1 }, 'a wall on a dry cell puts the next one on a cell with footing');
$is->($decide->(water => $dryHere, myWalls => [{ x => 3, y => 1, age => 0 }, { x => 4, y => 1, age => 0 }]),
	'move', undef, { x => 4, y => 1 }, 'and steps onto it once it is up');
is($decide->(water => $dryHere, gems => 0), undef, 'no Water Ball from a dry cell, even without a wall to move to');
$is->($decide->(water => sub { $_[0] == 6 && $_[1] == 1 }),
	'move', undef, { x => 6, y => 1 }, 'with no footing next door it walks to the nearest one');

# Swamp
my %bossAdjacent = (boss => { id => 'boss', x => 2, y => 2 }, myWalls => [{ x => 3, y => 1, age => 0 }, { x => 4, y => 1, age => 0 }]);
$is->($decide->(%bossAdjacent, mySwamps => []),
	'skill_ground', 'WZ_QUAGMIRE', { x => 3, y => 1 }, 'boss hitting the wall outside a swamp gets one under me');
$is->($decide->(%bossAdjacent),
	'skill_target', 'WZ_WATERBALL', { target => 'boss' }, 'boss already swamped is bolted');
$is->($decide->(boss => { id => 'boss', x => 2, y => 2 }, mySwamps => []),
	'skill_ground', 'MG_SAFETYWALL', { x => 4, y => 1 }, 'the spare wall comes before the swamp');
$is->($decide->(boss => { id => 'boss', x => 3, y => 6 }, mySwamps => []),
	'skill_target', 'WZ_WATERBALL', undef, 'a distant boss is not worth a swamp');
$is->($decide->(%bossAdjacent, mySwamps => [], skills => skills(WZ_QUAGMIRE => 1)),
	'skill_target', 'WZ_WATERBALL', undef, 'swamp on cooldown falls back to the bolt');

# Burst
$is->($decide->(eggs => [{ x => 5, y => 3 }, { x => 6, y => 3 }]),
	'skill_ground', 'WZ_VERMILION', { x => 3, y => 4 }, 'eggs near the boss get a burst on the boss');
like($decide->(eggs => [{ x => 5, y => 3 }, { x => 6, y => 3 }, { x => 20, y => 20 }])->{reason}, qr/2 egg/,
	'only eggs inside the splash are counted');
$is->($decide->(eggs => [{ x => 20, y => 20 }]),
	'skill_target', 'WZ_WATERBALL', undef, 'eggs out of the splash are left alone');
$is->($decide->(eggs => [{ x => 5, y => 3 }], skills => skills(WZ_VERMILION => 1)),
	'skill_target', 'WZ_WATERBALL', undef, 'burst on cooldown falls back to the bolt');

# Waiting
is($decide->(boss => { id => 'boss', x => 3, y => 11 }), undef, 'boss beyond cast range waits');
is($decide->(boss => { id => 'boss', x => 3, y => 11 }, eggs => [{ x => 3, y => 10 }]), undef, 'eggs around an out-of-range boss wait too');
is($decide->(me => { x => 3, y => 1, sp => 10 }), undef, 'no SP for the bolt waits');
is($decide->(postDelay => 1, myWalls => []), undef, 'post-cast delay waits even for a wall');
$is->($decide->(gems => 0, myWalls => []),
	'skill_target', 'WZ_WATERBALL', undef, 'without gems it fights unprotected rather than idle');

done_testing;
