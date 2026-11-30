package SafetyWall::Transition;

use strict;
use warnings;

use SafetyWall::Planner::Budget ();

use constant CONFIRMATION_GRACE => 2;
use constant RETRY_DELAY => 3;

sub new { return bless {}, $_[0] }

sub start {
	my ($self, $action, $state, $now) = @_;
	my $seconds = $action->{type} eq 'wall'
		? $state->{castSeconds}
		: SafetyWall::Planner::Budget::STEP_SECONDS;
	$self->{pending} = { %$action, until => $now + $seconds + CONFIRMATION_GRACE };
	return;
}

sub pending {
	my ($self, $state, $now) = @_;
	my $action = $self->{pending} or return undef;
	my $arrived = $action->{type} eq 'wall'
		? grep { _sameCell($_, $action) } @{ $state->{walls} }
		: _sameCell($state->{me}, $action) && !$state->{walking};
	if ($arrived) {
		delete $self->{pending};
		return undef;
	}
	if ($now >= $action->{until}) {
		$self->_retryLater($now);
		return undef;
	}
	return $action->{type};
}

sub coolingOff {
	my ($self, $now) = @_;
	return $now < ($self->{retryAfter} || 0);
}

sub rejectWall {
	my ($self, $now) = @_;
	my $action = $self->{pending} or return;
	$self->_retryLater($now) if $action->{type} eq 'wall';
	return;
}

sub _retryLater {
	my ($self, $now) = @_;
	delete $self->{pending};
	$self->{retryAfter} = $now + RETRY_DELAY;
	return;
}

sub _sameCell {
	my ($a, $b) = @_;
	return $a->{x} == $b->{x} && $a->{y} == $b->{y};
}

1;
