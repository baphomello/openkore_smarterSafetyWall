package SafetyWall::Planner::Recovery;

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance bestCell SEARCH_RANGE);

use constant DEFAULT_WALK_SPEED => 0.12;
use constant DIAGONAL_COST => 1.4;
use constant CAST_RANGE => 9;

sub new {
	my ($class, $mode) = @_;
	$mode //= 'return';
	die "recovery must be return, cast, or auto\n" unless $mode =~ /\A(?:return|cast|auto)\z/;
	return bless { mode => $mode }, $class;
}

sub choose {
	my ($self, $state, $placement) = @_;
	my $me = $state->{me};
	my $canCast = $state->{canCast} && $placement->free($state, $me);
	return $canCast ? $placement->action('wall', $me, 'restore protection after retreat') : undef
		if $state->{retreat};
	my $speed = $state->{walkSpeed} || DEFAULT_WALK_SPEED;
	my $travel = sub { return _travelSeconds($me, $_[0], $speed) };
	my $wall = $placement->ready($state, SEARCH_RANGE, sub {
		my ($candidate) = @_;
		return $candidate->{age} + $travel->($candidate) < 5 * $candidate->{level};
	}, $self->{mode} eq 'auto' ? $travel : undef);
	return undef unless $wall || $canCast;
	my $castSeconds = $state->{placementSeconds} // $state->{castSeconds} // 4;
	my $cast = $canCast && (!$wall || $self->{mode} eq 'cast'
		|| ($self->{mode} eq 'auto' && $castSeconds < $travel->($wall)));
	return $placement->action('wall', $me, 'restore protection under me') if $cast;
	my $action = $placement->action('move', $wall, 'return to a confirmed wall');
	$action->{travelSeconds} = $travel->($wall);
	return $action;
}

sub leaveProtectedLand {
	my ($self, $state, $placement) = @_;
	return undef unless $state->{canCast};
	my $me = $state->{me};
	my $cell = bestCell($me, SEARCH_RANGE, sub {
		return $placement->free($state, $_[0]) && $placement->reachable($state, $_[0]);
	});
	return undef unless $cell;
	return $placement->action('wall', $cell, 'prepare a wall outside protected land')
		if cellDistance($me, $cell) <= CAST_RANGE;
	return $placement->action('move', $cell, 'reach a cell outside protected land');
}

sub _travelSeconds {
	my ($from, $to, $speed) = @_;
	my $dx = abs($to->{x} - $from->{x});
	my $dy = abs($to->{y} - $from->{y});
	my $diagonal = $dx < $dy ? $dx : $dy;
	return $speed * ($dx + $dy + (DIAGONAL_COST - 2) * $diagonal);
}

1;
