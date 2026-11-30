use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use SafetyWall::Geometry qw(cellDistance pushStep pinned bestCell);

# A map wall down the left side, open floor to the right.
my @MAP = (
	'#######',
	'#.....#',
	'#.....#',
	'#.....#',
	'#.....#',
	'#######',
);

sub tile {
	my ($x, $y) = @_;
	return '#' if $y < 0 || $y >= @MAP || $x < 0 || $x >= length $MAP[$y];
	return substr($MAP[$y], $x, 1);
}
my $walkable = sub { return tile(@_) ne '#' };
my $cell = sub { return { x => $_[0], y => $_[1] } };

is(cellDistance($cell->(1, 1), $cell->(4, 3)), 3, 'distance is the larger axis gap');
is(cellDistance($cell->(2, 2), $cell->(2, 2)), 0, 'same cell is distance 0');

# Knockback direction as rAthena rounds it
is_deeply(pushStep($cell->(2, 2), $cell->(1, 2)), $cell->(0, 2), 'straight push');
is_deeply(pushStep($cell->(2, 2), $cell->(1, 1)), $cell->(0, 0), 'diagonal push');
is_deeply(pushStep($cell->(0, 0), $cell->(3, 1)), $cell->(4, 2), 'at exactly 3:1 this side rounds to the diagonal');
is_deeply(pushStep($cell->(0, 0), $cell->(-3, -1)), $cell->(-4, -1), 'and the opposite side to the axis, as the server does');
is_deeply(pushStep($cell->(0, 0), $cell->(4, 1)), $cell->(5, 1), 'past 3:1 the axis wins');
is(pushStep($cell->(2, 2), $cell->(2, 2)), undef, 'no direction from the same cell');

# The wall hug: map wall behind, monster on the open side
ok(pinned($cell->(1, 2), $cell->(2, 2), $walkable), 'monster beside: pushed into the map wall, so not pushed');
ok(pinned($cell->(1, 3), $cell->(2, 2), $walkable), 'monster on the diagonal: still into the map wall');
ok(!pinned($cell->(2, 3), $cell->(2, 2), $walkable), 'off the map wall: pushed onto open floor');
ok(!pinned($cell->(1, 2), $cell->(1, 3), $walkable), 'on the map wall with the monster along it: pushed along the wall');
ok(!pinned($cell->(1, 2), $cell->(1, 2), $walkable), 'no monster position, no pin');

# Cell search
my $open = sub { return $walkable->($_[0]{x}, $_[0]{y}) };
is_deeply(bestCell($cell->(3, 2), 3, sub { $_[0]{x} == 1 && $open->($_[0]) }), $cell->(1, 1), 'nearest accepted cell, first found on ties');
is(bestCell($cell->(3, 2), 0, sub { $_[0]{x} == 1 }), undef, 'nothing accepted within radius 0');
is_deeply(bestCell($cell->(3, 2), 1, $open, sub { $_[0]{x} + $_[0]{y} }), $cell->(4, 3), 'the best score wins');
my $notHere = sub { $open->($_[0]) && cellDistance($_[0], $cell->(3, 2)) > 0 };
is_deeply(bestCell($cell->(3, 2), 2, $notHere, sub { $_[0]{y} == 2 ? 1 : 0 }), $cell->(2, 2), 'score ties keep the nearer cell');

done_testing;
