package SafetyWall::Kore::Routes;

use strict;
use warnings;

use AI ();
use Exporter 'import';
use Globals qw($char $field);
use Scalar::Util qw(refaddr);

our @EXPORT_OK = qw(openkoreWalkOnTop isOpenkoreWalk dropAttackRoute attackApproach isPlayer canStep);

sub openkoreWalkOnTop {
	my ($self) = @_;
	return undef unless (AI::action() // '') eq 'route';
	my $route = AI::args();
	return $self->isOpenkoreWalk($route) ? $route : undef;
}

sub isOpenkoreWalk {
	my ($self, $task) = @_;
	return $task && ($task->{attackID} || $task->{runFromTarget})
		&& (!$task->{actor} || $self->isPlayer($task->{actor})) ? 1 : 0;
}

sub dropAttackRoute {
	my ($self, $route) = @_;
	AI::dequeue();
	my $id = $route->{attackID};
	return if !defined $id || $route->{runFromTarget};
	if ((AI::action() // '') eq 'attack' && (AI::args()->{ID} // '') eq $id) {
		AI::dequeue();
	}
	return;
}

sub attackApproach {
	my ($self, $route) = @_;
	return if !defined $route->{attackID} || $route->{runFromTarget};
	return { id => $route->{attackID}, cell => $route->{dest}{pos} };
}

sub isPlayer { return $_[1] && $char && refaddr($_[1]) == refaddr($char) }

# A direct step must not turn into a detour around an obstacle.
sub canStep {
	my ($self, $from, $to) = @_;
	return 0 unless $field->checkPathFree($from, $to);
	return Misc->can('isCellOccupied') && Misc::isCellOccupied($to, $char) ? 0 : 1;
}

1;
