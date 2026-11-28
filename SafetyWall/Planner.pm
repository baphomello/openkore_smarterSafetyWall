package SafetyWall::Planner;

# Where the next Safety Wall goes, or where to step, while a listed monster is
# close. The character stands on a wall; once that wall has taken the
# monster's configured number of attacks, or is about to run out, a new wall
# goes on the next cell of the pattern and the character steps onto it while
# the old one still holds. Fighting, chasing and healing stay with OpenKore.
#
# The first wall goes under the character wherever it stands (with footing),
# since walking anywhere first means taking hits. The pattern decides where
# the next ones go:
# - kite: a neighboring cell that touches a map wall when there is one, the
#   one farthest from the monster, so the fight drifts onto the map wall and
#   along it and the monster can only reach the character from the open side;
# - around: a neighboring cell next to the monster, so the fight stays in one
#   place.
#
# State: me {x, y}; threat {x, y}; walls [{x, y, level, age, attacks}] (my
# Safety Walls); walkable and footing, coderefs taking (x, y), where standing
# cells must pass footing; canCast, false when the wall cannot be cast now;
# hits, the attacks a wall takes before the move (default: all of the
# monster's attacks hit, so level + 1 minus a two-hit margin for the cast and
# the step).

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance isWallCell nearestCell bestNeighbor);

our @PATTERNS = qw(kite around);

sub new {
	my ($class, %args) = @_;
	my $pattern = $args{pattern} || 'kite';
	die "unknown pattern '$pattern' (use " . join(' or ', @PATTERNS) . ")\n" unless grep { $_ eq $pattern } @PATTERNS;
	return bless {
		pattern      => $pattern,
		dist         => defined $args{dist} ? $args{dist} : 2,
		expiryMargin => defined $args{expiryMargin} ? $args{expiryMargin} : 4,
		search       => 8,
	}, $class;
}

sub decide {
	my ($self, $state) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	return undef if !$threat || cellDistance($threat, $me) > $self->{dist};
	my $walls = $state->{walls} || [];
	my ($current) = grep { cellDistance($_, $me) == 0 } @$walls;
	my $standing = $self->_canStand($state, $me);
	return undef if $current && $standing && !$self->_spentReason($current, $state);

	my ($spare) = grep {
		cellDistance($_, $me) == 1 && cellDistance($_, $threat) > 0
			&& !$self->_spentReason($_, $state) && $self->_canStand($state, $_)
	} @$walls;
	return _action('move', $spare, 'step onto the new wall') if $spare;

	if ($current) {
		my $next = $self->_nextCell($state);
		if ($next) {
			my $why = $standing ? $self->_spentReason($current, $state) : 'no footing here';
			return $state->{canCast} ? _action('wall', $next, "new wall ($why)") : undef;
		}
	}
	if (!$standing) {
		my $cell = nearestCell($me, $self->{search}, sub { $self->_free($state, $_[0]) });
		return _action('move', $cell, 'reach a standing cell') if $cell;
	}
	return !$current && $state->{canCast} ? _action('wall', $me, 'wall under me') : undef;
}

sub _spentReason {
	my ($self, $wall, $state) = @_;
	my $hits = defined $state->{hits} ? $state->{hits} : $wall->{level} - 1;
	return "$wall->{attacks} attacks taken" if $wall->{attacks} >= $hits;
	return sprintf('%.0f s left', 5 * $wall->{level} - $wall->{age}) if 5 * $wall->{level} - $wall->{age} <= $self->{expiryMargin};
	return '';
}

sub _canStand {
	my ($self, $state, $cell) = @_;
	my ($walkable, $footing) = @$state{qw(walkable footing)};
	return $walkable->($cell->{x}, $cell->{y}) && (!$footing || $footing->($cell->{x}, $cell->{y})) ? 1 : 0;
}

# A standing cell with no wall of mine and no monster on it.
sub _free {
	my ($self, $state, $cell) = @_;
	return 0 if cellDistance($cell, $state->{threat}) == 0;
	return 0 if grep { cellDistance($_, $cell) == 0 } @{ $state->{walls} || [] };
	return $self->_canStand($state, $cell);
}

sub _nextCell {
	my ($self, $state) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	my $free = sub { $self->_free($state, $_[0]) };
	if ($self->{pattern} eq 'kite') {
		my ($walkable, $footing) = @$state{qw(walkable footing)};
		return bestNeighbor($me, $free, sub {
			(isWallCell($_[0]{x}, $_[0]{y}, $walkable, $footing) ? 100 : 0) + cellDistance($_[0], $threat);
		});
	}
	return bestNeighbor($me, sub { $free->($_[0]) && cellDistance($_[0], $threat) == 1 });
}

sub _action {
	my ($type, $cell, $reason) = @_;
	return { type => $type, x => $cell->{x}, y => $cell->{y}, reason => $reason };
}

1;
