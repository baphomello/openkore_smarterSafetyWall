use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use MvpTactician::Geometry qw(cellDistance isWallCell nearestCell bestNeighbor);

my @MAP = (
	'#########',
	'#~~~~~~.#',
	'#~~~~~~.#',
	'#~~~~~~.#',
	'#.......#',
	'#########',
);

sub tile {
	my ($x, $y) = @_;
	return '#' if $y < 0 || $y >= @MAP || $x < 0 || $x >= length $MAP[$y];
	return substr($MAP[$y], $x, 1);
}
my $walkable = sub { return tile(@_) ne '#' };
my $water = sub { return tile(@_) eq '~' };
my $cell = sub { return { x => $_[0], y => $_[1] } };
my $waterWall = sub { return isWallCell($_[0]{x}, $_[0]{y}, $walkable, $water) };

is(cellDistance($cell->(1, 1), $cell->(4, 3)), 3, 'distance is the larger axis gap');
is(cellDistance($cell->(2, 2), $cell->(2, 2)), 0, 'same cell is distance 0');

ok(isWallCell(1, 1, $walkable), 'corner cell touches the wall');
ok(!isWallCell(3, 2, $walkable), 'interior cell does not');
ok(!isWallCell(0, 0, $walkable), 'blocked cell is never a wall cell');
ok(isWallCell(7, 4, $walkable), 'dry edge cell is a wall cell without footing');
ok(!isWallCell(7, 4, $walkable, $water), 'dry edge cell fails a water footing');

is_deeply(nearestCell($cell->(3, 2), 3, $waterWall), $cell->(2, 1), 'nearest accepted cell from the middle');
is(nearestCell($cell->(3, 2), 0, $waterWall), undef, 'nothing accepted within radius 0');

my $away = sub { return cellDistance($_[0], $cell->(1, 2)) };
is_deeply(bestNeighbor($cell->(3, 1), $waterWall, $away), $cell->(4, 1), 'the best-scored neighbor wins');
is_deeply(bestNeighbor($cell->(3, 1), $waterWall), $cell->(2, 1), 'without a score the first accepted neighbor wins');
is(bestNeighbor($cell->(3, 3), $waterWall), undef, 'no accepted neighbor, no cell');

done_testing;
