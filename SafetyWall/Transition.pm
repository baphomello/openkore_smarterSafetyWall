package SafetyWall::Transition;

use strict;
use warnings;

use SafetyWall::Planner::Budget ();

use constant CONFIRMATION_GRACE => 2;
use constant INTERRUPT_RETRY_DELAY => 0.5;
use constant MAX_INTERRUPT_RETRY_DELAY => 4;
use constant RETRY_DELAY => 3;
use constant MAX_RETRY_DELAY => 24;

sub new { return bless {}, $_[0] }

sub start {
	my ($self, $action, $state, $now) = @_;
	my $seconds = $action->{type} eq 'wall'
		? $state->{castSeconds}
		: SafetyWall::Planner::Budget::STEP_SECONDS;
	$seconds = $action->{travelSeconds} if $action->{type} eq 'move'
		&& ($action->{travelSeconds} || 0) > $seconds;
	$self->{pending} = { %$action, requestedAt => $now, until => $now + $seconds + CONFIRMATION_GRACE };
	return;
}

sub pending {
	my ($self, $state, $now) = @_;
	my $action = $self->{pending} or return undef;
	return undef if $now >= $action->{until} || _arrived($state, $action);
	return $action->{type};
}

sub advance {
	my ($self, $state, $now) = @_;
	my $action = $self->{pending} or return;
	if (_arrived($state, $action)) {
		delete $self->{pending};
		delete $self->{retryDelay} if $action->{type} eq 'wall';
		delete $self->{interruptDelay} if $action->{type} eq 'move';
		return $now - $action->{requestedAt} if $action->{type} eq 'wall';
	} elsif ($now >= $action->{until}) {
		$self->_retryLater($action->{until});
	}
	return;
}

sub coolingOff {
	my ($self, $state, $now) = @_;
	my $action = $self->{pending};
	if ($action && $now >= $action->{until} && !_arrived($state, $action)) {
		return $now < $action->{until} + $self->_nextDelay;
	}
	return $now < ($self->{retryAfter} || 0);
}

sub _arrived {
	my ($state, $action) = @_;
	return $action->{type} eq 'wall'
		? scalar grep { _sameCell($_, $action) } @{ $state->{walls} }
		: _sameCell($state->{me}, $action) && !$state->{walking};
}

sub requestedWallLevel {
	my ($self, $wall, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'wall' && $now <= $action->{until} && _sameCell($wall, $action);
	return $action->{level};
}

sub confirmWall {
	my ($self, $walls, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'wall' && _arrived({ walls => $walls }, $action);
	return $self->advance({ walls => $walls }, $now);
}

sub wallCastStarted {
	my ($self, $packet, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'wall' && defined $packet->{x} && defined $packet->{y}
		&& defined $packet->{wait} && _sameCell($action, $packet);
	my $deadline = $now + $packet->{wait} / 1000 + CONFIRMATION_GRACE;
	$action->{until} = $deadline if $deadline > $action->{until};
	return;
}

sub moveStarted {
	my ($self, $destination, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'move' && $now < $action->{until}
		&& $destination && _sameCell($destination, $action);
	$action->{started} = 1;
	return;
}

sub moveInterrupted {
	my ($self, $position, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'move' && $action->{started} && $now < $action->{until}
		&& $position && !_sameCell($position, $action);
	delete $self->{pending};
	my $delay = $self->{interruptDelay} || 0;
	$self->{retryAfter} = $now + $delay;
	$delay = $delay ? 2 * $delay : INTERRUPT_RETRY_DELAY;
	$self->{interruptDelay} = $delay > MAX_INTERRUPT_RETRY_DELAY ? MAX_INTERRUPT_RETRY_DELAY : $delay;
	return 1;
}

sub rejectWall {
	my ($self, $now) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'wall';
	$self->_retryLater($now);
	return $action;
}

sub abandonWall {
	my ($self, $walls) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'wall';
	return if _arrived({ walls => $walls }, $action);
	delete $self->{pending};
	return 1;
}

sub abandonMove {
	my ($self, $position, $walking) = @_;
	my $action = $self->{pending} or return;
	return unless $action->{type} eq 'move';
	delete $self->{interruptDelay} if _arrived({ me => $position, walking => $walking }, $action);
	delete $self->{pending};
	return 1;
}

sub _retryLater {
	my ($self, $now) = @_;
	delete $self->{pending};
	$self->{retryDelay} = $self->_nextDelay;
	$self->{retryAfter} = $now + $self->{retryDelay};
	return;
}

sub _nextDelay {
	my ($self) = @_;
	my $delay = defined $self->{retryDelay} ? 2 * $self->{retryDelay} : RETRY_DELAY;
	return $delay > MAX_RETRY_DELAY ? MAX_RETRY_DELAY : $delay;
}

sub _sameCell {
	my ($a, $b) = @_;
	return $a->{x} == $b->{x} && $a->{y} == $b->{y};
}

1;
