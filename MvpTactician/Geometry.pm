package MvpTactician::Geometry;

# Cell arithmetic on plain {x, y} hashes. RO ranges and splash areas are
# square, so distances are Chebyshev distances. Walkable and footing tests
# are coderefs taking (x, y), so the module never touches a real map.

use strict;
use warnings;

use Exporter 'import';
our @EXPORT_OK = qw(cellDistance isWallCell nearestCell bestNeighbor);

my @NEIGHBORS = ([-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]);

sub cellDistance {
	my ($a, $b) = @_;
	my $dx = abs($a->{x} - $b->{x});
	my $dy = abs($a->{y} - $b->{y});
	return $dx > $dy ? $dx : $dy;
}

# A cell the character may stand on that touches an unwalkable one: the boss
# can only reach it from the open side.
sub isWallCell {
	my ($x, $y, $walkable, $footing) = @_;
	return 0 unless $walkable->($x, $y);
	return 0 if $footing && !$footing->($x, $y);
	for my $offset (@NEIGHBORS) {
		return 1 unless $walkable->($x + $offset->[0], $y + $offset->[1]);
	}
	return 0;
}

sub nearestCell {
	my ($from, $radius, $accept) = @_;
	my $best;
	for my $dx (-$radius .. $radius) {
		for my $dy (-$radius .. $radius) {
			my $cell = { x => $from->{x} + $dx, y => $from->{y} + $dy };
			next unless $accept->($cell);
			$best = $cell if !$best || cellDistance($from, $cell) < cellDistance($from, $best);
		}
	}
	return $best;
}

# The accepted neighbor with the highest score; ties keep the first one found.
sub bestNeighbor {
	my ($from, $accept, $score) = @_;
	my ($best, $bestScore);
	for my $offset (@NEIGHBORS) {
		my $cell = { x => $from->{x} + $offset->[0], y => $from->{y} + $offset->[1] };
		next unless $accept->($cell);
		my $value = $score ? $score->($cell) : 0;
		($best, $bestScore) = ($cell, $value) if !$best || $value > $bestScore;
	}
	return $best;
}

1;
