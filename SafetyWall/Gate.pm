package SafetyWall::Gate;

use strict;
use warnings;

use AI ();
use Log qw(warning);
use SafetyWall::Gate::Rotation;

use constant GUARD_NOTICE_INTERVAL => 5;

sub new {
	my ($class, $kore, $encounter) = @_;
	my $native = AI::Attack->can('shouldDeferSkill') ? 1 : 0;
	return bless { kore => $kore, encounter => $encounter, nativeAttackHook => $native,
		rotation => SafetyWall::Gate::Rotation->new($kore, $encounter, $native) }, $class;
}

sub useSettings {
	my ($self, $settings) = @_;
	$self->{settings} = $settings;
	$self->reset;
	return;
}

sub reset {
	my ($self) = @_;
	$self->{guardWait} = {};
	$self->{rotation}->reset;
	return;
}

sub rotation { return $_[0]{rotation} }

sub target {
	my ($self, $args, $now) = @_;
	return unless AI::state() == AI::AUTO;
	my $kore = $self->{kore};
	my $monster = $args->{monster};
	return unless $self->{settings}{monsters}{ $monster->{nameID} } && $kore->inGame && !$kore->movementPrevented;
	my $threat = $kore->monsterThreat($monster) or return;
	return if $threat->{distance} > $self->{settings}{planner}->distance;
	my $state = $self->{encounter}->state($now, $threat) or return;
	return if $state->{planner}->wallsReady($state);
	if ($state->{planner}->pattern eq 'hold' && !$state->{holdStrip} && !$state->{engaged}) {
		$state->{holdStrip} = $self->{encounter}->candidateStrip($state);
	}
	return unless $self->{encounter}->canProtect($state, $now);
	$args->{return} = 0;
	return;
}

sub slot {
	my ($self, $args, $now, $nativeCall) = @_;
	return unless AI::state() == AI::AUTO;
	my $prefix = $args->{prefix} || '';
	my ($slot) = $prefix =~ /^(attackSkillSlot|attackComboSlot|useSelf_skill)_\d+$/;
	my $kore = $self->{kore};
	my $rotation = $self->{rotation};
	return unless $kore->inGame && !$kore->movementPrevented && $args->{return};
	unless ($slot) {
		$rotation->available(0) if $prefix =~ /^(?:useSelf_item|partySkill|monsterSkill|doCommand)_\d+$/;
		return;
	}
	my $attack = $slot ne 'useSelf_skill';
	return if $attack && $self->{nativeAttackHook} && !$nativeCall;
	my $skill = $kore->configuredSkill($prefix) or return;
	my $guarded = $self->{settings}{guard}{$skill};
	unless ($attack || $guarded) {
		$rotation->available(0);
		return;
	}
	my $encounter = $self->{encounter};
	my $state = $self->_protectedState($now);
	unless ($state) {
		$rotation->available($attack, $prefix, $skill);
		delete $self->{guardWait}{$skill};
		return;
	}
	my $pending = $encounter->pendingAction($state, $now);
	if (($pending && $pending eq 'move') || ($attack && !$state->{ownWall})) {
		delete $self->{guardWait}{$skill};
		$rotation->deferAttack($attack, $prefix, $skill);
		$args->{return} = 0;
		return;
	}
	unless ($guarded) {
		$rotation->available($attack, $prefix, $skill);
		return;
	}
	my $seconds = $encounter->lockSeconds($skill);
	my $minimum = $kore->slotMinCastTime($prefix);
	$seconds = $minimum if $minimum > $seconds;
	if (!$state->{planner}->covers($state, $seconds)) {
		unless ($encounter->canImproveCoverage($state, $now, $seconds, $skill)) {
			$rotation->available($attack, $prefix, $skill);
			delete $self->{guardWait}{$skill};
			return;
		}
		$rotation->deferAttack($attack, $prefix, $skill);
		$args->{return} = 0;
		$rotation->denied($attack, $prefix, $skill, $seconds)
			unless $kore->skillOnCooldown($skill) || ($nativeCall && $kore->timedCombo($prefix));
		$self->_reportGuardWait($skill, $state, $seconds, $now);
	} else {
		$rotation->available($attack, $prefix, $skill);
		delete $self->{guardWait}{$skill};
	}
	return;
}

sub eligibleAttack {
	my ($self, $event, $now) = @_;
	return unless $self->{nativeAttackHook} && $self->{kore}->isPlayer($event->{actor});
	my $slot = { prefix => $event->{prefix}, return => 1 };
	$self->slot($slot, $now, 1);
	$event->{defer} = 1 unless $slot->{return};
	return;
}

sub _reportGuardWait {
	my ($self, $skill, $state, $seconds, $now) = @_;
	my $wait = $self->{guardWait}{$skill};
	if (!$wait || $now - $wait->{lastDenial} > 2 * GUARD_NOTICE_INTERVAL) {
		$self->{guardWait}{$skill} = { lastDenial => $now, nextNotice => $now + GUARD_NOTICE_INTERVAL };
		return;
	}
	$wait->{lastDenial} = $now;
	return if $now < $wait->{nextNotice};
	$wait->{nextNotice} = $now + GUARD_NOTICE_INTERVAL;
	warning sprintf("[smarterSafetyWall] Guard delayed %s: current protection cannot cover a %.2f s action lock at %.2f attacks/s.\n",
		$skill, $seconds, $state->{attackRate}), 'info';
	return;
}

sub vetoRoute {
	my ($self, $route, $now) = @_;
	my $kore = $self->{kore};
	return 0 unless $kore->isOpenkoreWalk($route) && !$kore->movementPrevented;
	if ($route->{runFromTarget}) {
		$self->{encounter}->noteRetreat($now, $route->{next_pos});
		return 0;
	}
	my $state = $self->_protectedState($now);
	return 0 unless $state;
	$self->{encounter}->approach->veto($kore->attackApproach($route));
	return 1;
}

sub candidates {
	my ($self, $args, $now) = @_;
	my $kore = $self->{kore};
	my $approach = $self->{encounter}->approach;
	return unless $approach->hasVetoes && @{ $args->{possibleTargets} } && $kore->inGame
		&& !$kore->movementPrevented && $kore->isPlayer($args->{actor})
		&& AI::state() == AI::AUTO;
	unless ($self->_protectedState($now)) {
		$approach->reset;
		return;
	}
	my $from = $kore->me;
	@{ $args->{possibleTargets} } = grep { !$approach->excludes($_, $from) } @{ $args->{possibleTargets} };
	return;
}

sub _protectedState {
	my ($self, $now) = @_;
	my $encounter = $self->{encounter};
	my $state = $encounter->state($now);
	return $state if $encounter->engagedNearby($state) && $encounter->canProtect($state, $now);
	return undef;
}

sub covers {
	my ($self, $state, $skill) = @_;
	return 1 unless $state;
	return 0 unless $state->{ownWall} && !$state->{walking} && !$self->{kore}->walkQueued;
	my $seconds = $self->{encounter}->lockSeconds($skill);
	return $state->{planner}->covers($state, $seconds) ? 1 : 0;
}

1;
