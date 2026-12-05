package SafetyWall::Planner::Recovery;

use strict;
use warnings;

use SafetyWall::Geometry qw(SEARCH_RANGE);

use constant DEFAULT_WALK_SPEED => 0.12;
use constant DIAGONAL_COST => 1.4;

sub new {
	my ($class, $mode) = @_;
	$mode //= 'return';
	die "recovery must be return, cast, or auto\n" unless $mode =~ /\A(?:return|cast|auto)\z/;
	return bless { mode => $mode }, $class;
}

sub choose {
	my ($self, $state, $placement) = @_;
	my $me = $state->{me};
	my $speed = $state->{walkSpeed} || DEFAULT_WALK_SPEED;
	my $travel = sub { return _travelSeconds($me, $_[0], $speed) };
	my $wall = $placement->ready($state, SEARCH_RANGE, sub {
		my ($candidate) = @_;
		return 0 if $state->{canStep} && !$state->{canStep}->($candidate);
		return $candidate->{age} + $travel->($candidate) < 5 * $candidate->{level};
	}, $self->{mode} eq 'auto' ? $travel : undef);
	my $canCast = $state->{canCast} && $placement->free($state, $me);
	return undef unless $wall || $canCast;
	my $castSeconds = $state->{placementSeconds} // $state->{castSeconds} // 4;
	my $cast = $canCast && (!$wall || $self->{mode} eq 'cast'
		|| ($self->{mode} eq 'auto' && $castSeconds < $travel->($wall)));
	return $placement->action('wall', $me, 'restore protection under me') if $cast;
	my $action = $placement->action('move', $wall, 'return to a confirmed wall');
	$action->{travelSeconds} = $travel->($wall);
	return $action;
}

sub _travelSeconds {
	my ($from, $to, $speed) = @_;
	my $dx = abs($to->{x} - $from->{x});
	my $dy = abs($to->{y} - $from->{y});
	my $diagonal = $dx < $dy ? $dx : $dy;
	return $speed * ($dx + $dy + (DIAGONAL_COST - 2) * $diagonal);
}

1;
