package SafetyWall::Encounter;

use strict;
use warnings;
use List::Util qw(max);

use SafetyWall::Approach;
use SafetyWall::Cycle;
use SafetyWall::HoldState;
use SafetyWall::Ledger;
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
		timing     => SafetyWall::Timing->new,
		transition => SafetyWall::Transition->new,
		approach   => SafetyWall::Approach->new($kore),
	}, $class;
}

sub useSettings {
	my ($self, $settings) = @_;
	$self->{settings} = $settings;
	$self->{hold} = SafetyWall::HoldState->new;
	$self->{approach}->reset;
	$self->endCycle;
	return;
}

sub beginCycle { $_[0]{cycle} = SafetyWall::Cycle->new; return }
sub endCycle { delete $_[0]{cycle}; return }
sub approach { return $_[0]{approach} }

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
	$self->{hold} = SafetyWall::HoldState->new;
	$self->{ledger} = SafetyWall::Ledger->new;
	$self->{timing}->resetEncounter;
	$self->{kore}->castLock->reset;
	$self->{kore}->resetVolley;
	$self->{kore}->ground->clearRejected;
	$self->{transition} = SafetyWall::Transition->new;
	$self->{approach}->reset;
	return;
}

sub sync {
	my ($self, $now, %options) = @_;
	my $kore = $self->{kore};
	$self->_invalidatePlans;
	$self->{ledger}->sync($kore->ground->ownWalls, $now, %options,
		missingLevel => sub { $self->{transition}->requestedWallLevel($_[0], $now) });
	return;
}

sub sampleLock {
	my ($self, $skill, $now) = @_;
	$self->{timing}->sampleLock($skill, $now);
	return;
}

sub lockSeconds {
	my ($self, $skill) = @_;
	return $self->{timing}->lockSeconds($skill);
}

sub recordAttack {
	my ($self, $now, $sourceID, $damage, $isSkill, $luckyDodge) = @_;
	$self->_invalidatePlans;
	$self->{timing}->recordAttack($now);
	$self->{ledger}->attacked($self->{kore}->me, $damage, $isSkill) unless $luckyDodge;
	my $nameID = $damage && $damage > 0 && $self->{kore}->monsterNameID($sourceID);
	if ($nameID && $self->{settings}{monsters}{$nameID}) {
		my $seen = \$self->{damageSeen}{$nameID}{ $isSkill ? 'skill' : 'melee' };
		$$seen = $damage if !$$seen || $damage > $$seen;
	}
	return;
}

sub engagedNearby {
	my ($self, $state) = @_;
	return 0 unless $state && $state->{engaged};
	return $state->{threat}{distance} <= $state->{planner}->distance || @{ $state->{holdStrip} || [] } ? 1 : 0;
}

sub nextAction {
	my ($self, $state, $now, $afterLock) = @_;
	return undef if $state->{foreignWall};
	return undef if $self->pendingAction($state, $now) || $self->{transition}->coolingOff($state, $now);
	my $kore = $self->{kore};
	my $level = $kore->wallLevel($self->{settings}{level});
	$state->{canCast} = $kore->canCast($level, $afterLock, $self->{settings}{withoutGemstone});
	my $approach = $self->{approach};
	my $action = $approach->hasVetoes && $self->engagedNearby($state) && $approach->action($state);
	$action ||= $self->_calculate('decide', $state) or return undef;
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

sub moveStarted {
	my ($self, $destination, $now) = @_;
	$self->{transition}->moveStarted($destination, $now);
	return;
}

sub moveInterrupted {
	my ($self, $position, $now) = @_;
	$self->_invalidatePlans if $self->{transition}->moveInterrupted($position, $now);
	return;
}

sub wallRejected {
	my ($self, $now, $locationFailure) = @_;
	$self->_invalidatePlans;
	my $action = $self->{transition}->rejectWall($now);
	$self->{kore}->ground->reject($action, $now) if $action && $locationFailure;
	return;
}

sub candidateStrip { return $_[0]->_calculate('holdStrip', $_[1]) }

sub planningState {
	my ($self, $now) = @_;
	my $state = $self->state($now) or return;
	my $strip = $self->{hold}->update($state, $now, sub { $self->candidateStrip($_[0]) });
	$self->{transition}->advance($state, $now);
	return ($state, $strip);
}

sub state {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	my $map = $kore->mapName;
	$threat ||= $kore->nearestMonster($self->{settings}{monsters},
		$self->{hold}->preferred($map, $now), $self->{settings}{planner}->distance) or return undef;
	my $profile = $self->{settings}{monsters}{ $threat->{nameID} };
	my $seen = $self->{damageSeen}{ $threat->{nameID} } || {};
	my $water = ($self->{settings}{waterOnly} || $profile->{planner}->prefersWater) ? $kore->water : undef;
	my $me = $kore->me;
	my $walking = $kore->walking;
	my $ground = $kore->ground->inspect($me, $now);
	return {
		planner    => $profile->{planner},
		holdStrip  => scalar $self->{hold}->cellsFor($map, $threat->{id}, $now),
		me         => $me,
		walking    => $walking,
		ownWall    => $ground->{ownWall},
		foreignWall => !$walking && $ground->{foreignWall},
		threat     => $threat,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $self->{ledger}->walls($now),
		blocked    => $ground->{blocked},
		walkable   => $kore->walkable,
		footing    => $self->{settings}{waterOnly} ? $water : undef,
		water      => $water,
		dryHere    => $water && $kore->knownDry($me),
		hits       => $profile->{hits},
		attackRate => $self->{timing}->attackRate($now),
		castSeconds => $self->lockSeconds('MG_SAFETYWALL'),
		poolBase    => $kore->wallPoolBase,
		meleeDamage => max(grep { defined } $profile->{damage}, $seen->{melee}),
		skillDamage => max(grep { defined } $profile->{skillDamage}, $seen->{skill}),
	};
}

1;
