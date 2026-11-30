package SafetyWall::Geometry;

# Cell arithmetic on plain {x, y} hashes. RO ranges are square, so distances
# are Chebyshev distances. Walkable and footing tests are coderefs taking
# (x, y), so the module never touches a real map.

use strict;
use warnings;

use Exporter 'import';
our @EXPORT_OK = qw(cellDistance pushStep pinned hugRun hugStrip withinWallDistance bestCell
	STEP_RANGE SEARCH_RANGE PULL_REACH);

use constant {
	STEP_RANGE   => 2,
	SEARCH_RANGE => 15,
	PULL_REACH   => 12,
};

my @SIDES = ([1, 0], [-1, 0], [0, 1], [0, -1]);

sub cellDistance {
	my ($a, $b) = @_;
	my $dx = abs($a->{x} - $b->{x});
	my $dy = abs($a->{y} - $b->{y});
	return $dx > $dy ? $dx : $dy;
}

# The cell a knockback from `from` pushes a unit on `to` into first. Ported
# from rAthena (skill_blown, map_calc_dir_xy): the direction from the unit to
# the source, rounded to one of eight (an axis wins once it is three times
# the other, with the server's uneven edges), then reversed.
sub pushStep {
	my ($from, $to) = @_;
	my $dx = $from->{x} - $to->{x};
	my $dy = $from->{y} - $to->{y};
	return undef if !$dx && !$dy;
	my ($vx, $vy);
	if ($dx >= 0 && $dy >= 0) {
		($vx, $vy) = $dx >= $dy * 3 ? (1, 0) : $dx * 3 < $dy ? (0, 1) : (1, 1);
	} elsif ($dx >= 0) {
		($vx, $vy) = $dx >= -$dy * 3 ? (1, 0) : $dx * 3 < -$dy ? (0, -1) : (1, -1);
	} elsif ($dy <= 0) {
		($vx, $vy) = $dx * 3 >= $dy ? (0, -1) : $dx < $dy * 3 ? (-1, 0) : (-1, -1);
	} else {
		($vx, $vy) = -$dx * 3 <= $dy ? (0, 1) : -$dx > $dy * 3 ? (-1, 0) : (-1, 1);
	}
	return { x => $to->{x} - $vx, y => $to->{y} - $vy };
}

# Whether a knockback from `from` leaves a unit on `cell` in place: the server
# stops a push at the first cell that cannot be walked (path_blown_halt).
sub pinned {
	my ($cell, $from, $walkable) = @_;
	my $step = pushStep($from, $cell) or return 0;
	return $walkable->($step->{x}, $step->{y}) ? 0 : 1;
}

# The map wall side a cell hugs: the three cells behind it cannot be walked
# and the three in front can. A monster in front, or beside it in front,
# pushes the character into the wall, and none of those cells is blocked, so
# a monster is never forced to stand on the line itself (a lone obstacle in
# front, like a candelabra, would leave it only the cells along the line).
sub hugSide {
	my ($cell, $walkable) = @_;
	my ($x, $y) = @$cell{qw(x y)};
	return undef unless $walkable->($x, $y);
	SIDE: for my $side (@SIDES) {
		my ($dx, $dy) = @$side;
		for my $k (-1, 0, 1) {
			my ($ax, $ay) = ($k * $dy, $k * $dx);
			next SIDE if $walkable->($x + $dx + $ax, $y + $dy + $ay);
			next SIDE unless $walkable->($x - $dx + $ax, $y - $dy + $ay);
		}
		return $side;
	}
	return undef;
}

# How many cells in a row, this one included, hug the same straight map wall
# (at most `cap`): the room the character has to move along it.
sub hugRun {
	my ($cell, $walkable, $cap) = @_;
	my $side = hugSide($cell, $walkable) or return 0;
	my ($ax, $ay) = ($side->[1], $side->[0]);
	my $run = 1;
	for my $direction (1, -1) {
		for my $k (1 .. $cap) {
			my $other = hugSide({ x => $cell->{x} + $direction * $k * $ax, y => $cell->{y} + $direction * $k * $ay }, $walkable);
			last unless $other && $other == $side;
			$run++;
		}
	}
	return $run < $cap ? $run : $cap;
}

sub hugStrip {
	my ($cell, $walkable, $footing, $limit) = @_;
	my $side = hugSide($cell, $walkable) or return [];
	return [] if $footing && !$footing->(@$cell{qw(x y)});
	my @cells = ($cell);
	my @open = (1, 1);
	for my $offset (1 .. $limit - 1) {
		last unless $open[0] || $open[1];
		for my $i (0, 1) {
			next unless $open[$i];
			my $step = $i ? -$offset : $offset;
			my $x = $cell->{x} + $step * $side->[1];
			my $y = $cell->{y} + $step * $side->[0];
			my $next = {x => $x, y => $y};
			my $nextSide = hugSide($next, $walkable);
			unless ($nextSide && $nextSide == $side && (!$footing || $footing->($x, $y))) {
				$open[$i] = 0;
				next;
			}
			push @cells, $next;
			return \@cells if @cells == $limit;
		}
	}
	return \@cells;
}

sub withinWallDistance {
	my ($cell, $walkable, $limit) = @_;
	return 0 unless $walkable->(@$cell{qw(x y)});
	for my $side (@SIDES) {
		my ($dx, $dy) = @$side;
		my ($x, $y) = @$cell{qw(x y)};
		for (1 .. $limit) {
			unless ($walkable->($x + $dx, $y + $dy)) {
				my $face = hugSide({x => $x, y => $y}, $walkable);
				return 1 if $face && $face == $side;
				last;
			}
			$x += $dx;
			$y += $dy;
		}
	}
	return 0;
}

# The accepted cell within `radius` of `from` with the highest score (by
# default the nearest one); ties keep the nearer cell, then the first found.
sub bestCell {
	my ($from, $radius, $accept, $score) = @_;
	my ($best, $bestScore, $bestDistance);
	for my $dy (-$radius .. $radius) {
		for my $dx (-$radius .. $radius) {
			my $cell = { x => $from->{x} + $dx, y => $from->{y} + $dy };
			next unless $accept->($cell);
			my $distance = cellDistance($from, $cell);
			my $value = $score ? $score->($cell) : -$distance;
			next if $best && ($value < $bestScore || ($value == $bestScore && $distance >= $bestDistance));
			($best, $bestScore, $bestDistance) = ($cell, $value, $distance);
		}
	}
	return $best;
}

1;
