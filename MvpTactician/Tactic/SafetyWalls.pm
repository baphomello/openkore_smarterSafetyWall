package MvpTactician::Tactic::SafetyWalls;

# Fight a melee boss from Safety Walls: keep a wall under the character and,
# while the boss is close, a spare one on a neighboring cell to step onto when
# the first breaks or runs out. A swamp under the character makes the boss
# miss more, and a miss does not wear the wall down; it is centred on the
# character because a melee boss stays within its 5x5 area while hitting.
# Area spells go on the boss: its eggs spawn within reach of a splash centred
# on it, and aiming at one egg can miss the next. Bolts hit the boss otherwise.
#
# The pattern decides where the walls go:
# - kite walks along a map wall away from the boss, which can then only reach
#   the character from the open side;
# - around circles the boss on cells next to it, so the boss, its eggs and the
#   swamp stay in one place.
#
# Water Ball only casts from a water cell, so the state's water test is the
# footing every standing cell must pass. The decision is pure: it reads a
# state snapshot and returns one action, or undef to wait.

use strict;
use warnings;

use MvpTactician::Geometry qw(cellDistance isWallCell nearestCell bestNeighbor);

our @PATTERNS = qw(kite around);

sub new {
	my ($class, %args) = @_;
	my $pattern = $args{pattern} || 'kite';
	die "Unknown Safety Wall pattern '$pattern'\n" unless grep { $_ eq $pattern } @PATTERNS;
	return bless {
		pattern     => $pattern,
		wall        => 'MG_SAFETYWALL',
		swamp       => 'WZ_QUAGMIRE',
		burst       => 'WZ_VERMILION',
		bolt        => 'WZ_WATERBALL',
		burstRadius => 6,
		castRange   => 9,
		dangerRange => 2,
		standSearch => 8,
		# Level 10 lasts 50 s. Leaving 4 s spare covers a Water Ball volley,
		# during which the character cannot walk.
		wallLife    => 50,
		wallMargin  => 4,
	}, $class;
}

sub decide {
	my ($self, $state) = @_;
	my $boss = $state->{boss} or return undef;
	my $me = $state->{me};
	my $allWalls = $state->{myWalls} || [];
	my @walls = grep { ($_->{age} || 0) < $self->{wallLife} - $self->{wallMargin} } @$allWalls;
	my $onWall = grep { cellDistance($_, $me) == 0 } @walls;
	my $standing = $self->_canStand($state, $me);

	# A wall on a cell that turned out to have no footing still protects, so
	# the next wall goes down before the character steps off it.
	if (!$onWall || !$standing) {
		my ($spare) = grep { cellDistance($_, $me) == 1 && cellDistance($_, $boss) > 0 && $self->_canStand($state, $_) } @walls;
		return _move($spare, 'step onto the spare wall') if $spare;
		my $next = $onWall ? $self->_nextWallCell($state, $allWalls) : undef;
		if ($next) {
			return _ground($self->{wall}, $next, 'wall a cell with footing') if $self->_ready($state, $self->{wall});
		} elsif (!$standing) {
			my $cell = nearestCell($me, $self->{standSearch}, sub { $self->_canStand($state, $_[0]) });
			return _move($cell, 'reach a standing cell') if $cell;
		}
		return _ground($self->{wall}, $me, 'wall under me') if !$onWall && $self->_ready($state, $self->{wall});
	} elsif ($self->_inDanger($state) && !grep({ cellDistance($_, $me) == 1 } @walls) && $self->_ready($state, $self->{wall})) {
		my $next = $self->_nextWallCell($state, $allWalls);
		return _ground($self->{wall}, $next, 'pre-place the spare wall') if $next;
	}

	if ($self->_inDanger($state) && !grep({ cellDistance($_, $boss) == 0 } @{ $state->{mySwamps} || [] })
		&& $self->_ready($state, $self->{swamp})) {
		return _ground($self->{swamp}, $me, 'swamp the boss');
	}

	my $bossInRange = cellDistance($boss, $me) <= $self->{castRange};
	my $eggs = grep { cellDistance($_, $boss) <= $self->{burstRadius} } @{ $state->{eggs} || [] };
	if ($eggs && $bossInRange && $self->_ready($state, $self->{burst})) {
		return _ground($self->{burst}, $boss, "burst $eggs egg(s) around the boss");
	}

	if ($bossInRange && $standing && $self->_ready($state, $self->{bolt})) {
		return { type => 'skill_target', skill => $self->{bolt}, target => $boss->{id}, reason => 'bolt the boss' };
	}
	return undef;
}

sub _canStand {
	my ($self, $state, $cell) = @_;
	return isWallCell($cell->{x}, $cell->{y}, $state->{walkable}, $state->{water}) if $self->{pattern} eq 'kite';
	return $state->{walkable}->($cell->{x}, $cell->{y}) && $state->{water}->($cell->{x}, $cell->{y}) ? 1 : 0;
}

# Expiring walls still occupy their cell, so every wall counts as taken.
sub _nextWallCell {
	my ($self, $state, $walls) = @_;
	my $boss = $state->{boss};
	my $free = sub {
		my ($cell) = @_;
		return 0 if cellDistance($cell, $boss) == 0 || grep { cellDistance($_, $cell) == 0 } @$walls;
		return $self->_canStand($state, $cell);
	};
	if ($self->{pattern} eq 'kite') {
		return bestNeighbor($state->{me}, $free, sub { cellDistance($_[0], $boss) });
	}
	return bestNeighbor($state->{me}, sub { $free->($_[0]) && cellDistance($_[0], $boss) == 1 });
}

sub _inDanger {
	my ($self, $state) = @_;
	return 1 if cellDistance($state->{boss}, $state->{me}) <= $self->{dangerRange};
	return scalar grep { cellDistance($_, $state->{me}) <= 1 } @{ $state->{adds} || [] };
}

sub _ready {
	my ($self, $state, $handle) = @_;
	my $skill = $state->{skills}{$handle} or return 0;
	return 0 if !$skill->{level} || $skill->{coolingDown} || $state->{postDelay};
	return 0 if $state->{me}{sp} < ($skill->{sp} || 0);
	return 0 if $handle eq $self->{wall} && !$state->{gems};
	return 1;
}

sub _move {
	my ($cell, $reason) = @_;
	return { type => 'move', x => $cell->{x}, y => $cell->{y}, reason => $reason };
}

sub _ground {
	my ($skill, $cell, $reason) = @_;
	return { type => 'skill_ground', skill => $skill, x => $cell->{x}, y => $cell->{y}, reason => $reason };
}

1;
