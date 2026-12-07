package SafetyWall::Encounter;

use strict;
use warnings;
use SafetyWall::Encounter::Events;
use SafetyWall::Encounter::State;

use SafetyWall::Approach;
use SafetyWall::Cycle;
use SafetyWall::HoldState;
use SafetyWall::Ledger;
use SafetyWall::Retreat;
use SafetyWall::Timing;
use SafetyWall::Transition;

use constant UNAVAILABLE_NOTICE_INTERVAL => 5;

sub new {
	my ($class, $kore, $settings) = @_;
	return bless {
		kore       => $kore,
		settings   => $settings,
		hold       => SafetyWall::HoldState->new,
		ledger     => SafetyWall::Ledger->new,
		retreat    => SafetyWall::Retreat->new,
		timing     => SafetyWall::Timing->new($settings->{skillLocks}),
		transition => SafetyWall::Transition->new,
		approach   => SafetyWall::Approach->new($kore),
	}, $class;
}

sub useSettings {
	my ($self, $settings) = @_;
	$self->{settings} = $settings;
	$self->{timing}->useMinimums($settings->{skillLocks});
	$self->{hold} = SafetyWall::HoldState->new;
	$self->{approach}->reset;
	$self->endCycle;
	return;
}

sub beginCycle { $_[0]{cycle} = SafetyWall::Cycle->new; return }
sub endCycle { delete $_[0]{cycle}; return }
sub approach { return $_[0]{approach} }

sub noteRetreat { return SafetyWall::Encounter::Events::noteRetreat(@_) }
sub retreatStarted { return SafetyWall::Encounter::Events::retreatStarted(@_) }

sub _invalidatePlans { $_[0]->beginCycle if $_[0]{cycle}; return }

sub _calculate {
	my ($self, $method, $state) = @_;
	return $self->{cycle}->calculate($method, $state) if $self->{cycle};
	return $state->{planner}->$method($state);
}

sub mapChanged {
	my ($self) = @_;
	$self->endCycle;
	delete $self->{nextUnavailableNotice};
	delete $self->{lastProtected};
	$self->{hold} = SafetyWall::HoldState->new;
	$self->{ledger} = SafetyWall::Ledger->new;
	$self->{retreat}->reset;
	$self->{timing}->resetEncounter;
	$self->{kore}->castLock->reset;
	$self->{kore}->resetVolley;
	$self->{kore}->ground->clearRejected;
	$self->{kore}->water->clear;
	$self->{transition} = SafetyWall::Transition->new;
	$self->{approach}->reset;
	return;
}

sub sync {
	my ($self, $now, %options) = @_;
	my $kore = $self->{kore};
	$self->_invalidatePlans;
	$self->{ledger}->sync($kore->ground->ownWalls, $now, %options,
		occupied => $kore->walking ? undef : $kore->me,
		missingLevel => sub { $self->{transition}->requestedWallLevel($_[0], $now) });
	return;
}

sub observeWalls {
	my ($self, $now) = @_;
	$self->sync($now);
	my $confirmation = $self->{transition}->confirmWall($self->{ledger}->walls($now), $now);
	$self->{timing}->recordWallConfirmation($confirmation) if defined $confirmation;
	return;
}

sub sampleLock { $_[0]{timing}->sampleLock(@_[1 .. $#_]); return }

sub lockSeconds { return $_[0]{timing}->lockSeconds($_[1]) }

sub discardLock { $_[0]{timing}->discardLock($_[1]); return }

sub confirmLock { $_[0]{timing}->confirmLock(@_[1 .. $#_]); return }

sub recordAttack { return SafetyWall::Encounter::Events::recordAttack(@_) }

sub engagedNearby {
	my ($self, $state) = @_;
	return 0 unless $state && $state->{engaged};
	return $state->{recentDisplacement} || $state->{threat}{distance} <= $state->{planner}->distance
		|| @{ $state->{holdStrip} || [] } ? 1 : 0;
}

sub nextAction {
	my ($self, $state, $now, $afterLock, $rotation) = @_;
	return undef if $state->{foreignWall};
	return undef if $self->pendingAction($state, $now) || $self->{transition}->coolingOff($state, $now);
	my $kore = $self->{kore};
	my $level = $kore->wallLevel($self->{settings}{level});
	$state->{canCast} = $kore->canCast($level, $afterLock, $self->{settings}{withoutGemstone});
	my $approach = $self->{approach};
	my $action = $approach->hasVetoes && $self->engagedNearby($state) && $approach->action($state);
	$action ||= $self->_calculate('decide', $state);
	for my $guarded (@{ $rotation || [] }) {
		last if $action;
		$action = $state->{planner}->rotateFor($state, @$guarded{qw(seconds skill)});
	}
	return undef unless $action;
	# An uncovered approach only helps if we can put up a wall after moving.
	return undef if $action->{type} eq 'move' && !$state->{canCast}
		&& !grep { $_->{x} == $action->{x} && $_->{y} == $action->{y} } @{ $state->{walls} };
	$action->{level} = $level if $action->{type} eq 'wall';
	return $action;
}

sub canProtect {
	my ($self, $state, $now) = @_;
	return 0 if $state->{foreignWall};
	return 1 if $self->pendingAction($state, $now) || $state->{planner}->currentWallReady($state);
	return $self->nextAction($state, $now, 1) ? 1 : 0;
}

sub canImproveCoverage { return SafetyWall::Encounter::Events::canImproveCoverage(@_) }

sub shouldReportUnavailable {
	my ($self, $state, $now) = @_;
	return 0 if $now < ($self->{nextUnavailableNotice} || 0);
	return 0 unless $self->engagedNearby($state);
	return 0 if $state->{foreignWall};
	return 0 if $self->pendingAction($state, $now) || $state->{planner}->currentWallReady($state);
	$self->{nextUnavailableNotice} = $now + UNAVAILABLE_NOTICE_INTERVAL;
	return 1;
}

sub pendingAction {
	my ($self, $state, $now) = @_;
	return $self->{transition}->pending($state, $now);
}

sub actionRequested {
	my ($self, $action, $state, $now) = @_;
	$self->_invalidatePlans;
	$self->{transition}->start($action, $state, $now);
	return;
}

sub wallCastStarted { $_[0]{transition}->wallCastStarted(@_[1, 2]); return }

sub wallPrevented { return SafetyWall::Encounter::Events::wallPrevented(@_) }
sub stepPrevented { return SafetyWall::Encounter::Events::stepPrevented(@_) }

sub moveStarted { $_[0]{transition}->moveStarted(@_[1, 2]); return }

sub moveInterrupted { return SafetyWall::Encounter::Events::moveInterrupted(@_) }

sub wallRejected { return SafetyWall::Encounter::Events::wallRejected(@_) }

sub candidateStrip { return $_[0]->_calculate('holdStrip', $_[1]) }

sub planningState {
	my ($self, $now) = @_;
	my $state = $self->state($now) or return;
	my $strip = $self->{hold}->update($state, $now, sub { $self->candidateStrip($_[0]) });
	SafetyWall::Encounter::State::rememberProtection($self, $state, $now);
	my $confirmation = $self->{transition}->advance($state, $now);
	$self->{timing}->recordWallConfirmation($confirmation) if defined $confirmation;
	$state->{placementSeconds} = $self->{timing}->wallConfirmationSeconds;
	return ($state, $strip);
}

sub state { return SafetyWall::Encounter::State::build(@_) }

1;
