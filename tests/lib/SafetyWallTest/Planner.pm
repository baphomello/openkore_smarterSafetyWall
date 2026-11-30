package SafetyWallTest::Planner;

use strict;
use warnings;
use Exporter 'import';
use Test::More;

our @EXPORT_OK = qw(wall state_with tile is_action hug_state hug_walkable);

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

sub is_action {
	my ($action, $type, $where, $name) = @_;
	is($action && $action->{type}, $type, "$name: type");
	is_deeply($action && { x => $action->{x}, y => $action->{y} }, $where, "$name: cell") if $where;
}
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
sub hug_walkable { my ($x, $y) = @_; return $y >= 0 && $y < @HUG && $x >= 0 && $x < length $HUG[$y] && substr($HUG[$y], $x, 1) eq '.' }

sub hug_state {
	return state_with(me => { x => 1, y => 4 }, threat => { x => 2, y => 4 }, walls => [wall(1, 4)],
		walkable => \&hug_walkable, footing => undef, map => 'hug', @_);
}

1;
