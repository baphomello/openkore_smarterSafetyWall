package SafetyWall::Gate;

use strict;
use warnings;

use AI ();
use Log qw(warning);

use constant GUARD_NOTICE_INTERVAL => 5;

sub new {
	my ($class, $kore, $encounter) = @_;
	return bless { kore => $kore, encounter => $encounter }, $class;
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
	return;
}

# Wait to initiate an attack if a wall can still be prepared.
sub target {
	my ($self, $args, $now) = @_;
	my $kore = $self->{kore};
	my $monster = $args->{monster};
	return unless $self->{settings}{monsters}{ $monster->{nameID} } && $kore->inGame;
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

# Casting while stepping can interrupt the move onto the new wall.
sub slot {
	my ($self, $args, $now) = @_;
	my $prefix = $args->{prefix} || '';
	my ($slot) = $prefix =~ /^(attackSkillSlot|attackComboSlot|useSelf_skill)_\d+$/;
	my $kore = $self->{kore};
	return unless $slot && $kore->inGame && $args->{return};
	my $attack = $slot ne 'useSelf_skill';
	my $skill = $kore->configuredSkill($prefix) or return;
	my $guarded = $self->{settings}{guard}{$skill};
	return unless $attack || $guarded;
	my $encounter = $self->{encounter};
	my $state = $encounter->state($now);
	unless ($encounter->engagedNearby($state) && $encounter->canProtect($state, $now)) {
		delete $self->{guardWait}{$skill};
		return;
	}
	my $pending = $encounter->pendingAction($state, $now);
	if (($pending && $pending eq 'move') || ($attack && !$self->_onMyWall)) {
		delete $self->{guardWait}{$skill};
		$args->{return} = 0;
		return;
	}
	return unless $guarded;
	my $seconds = $encounter->lockSeconds($skill);
	if ($skill eq 'WZ_WATERBALL' && $state->{dryHere}) {
		delete $self->{guardWait}{$skill};
		$args->{return} = 0;
	} elsif (!$state->{planner}->covers($state, $seconds)) {
		$args->{return} = 0;
		$self->_reportGuardWait($skill, $state, $seconds, $now);
	} else {
		delete $self->{guardWait}{$skill};
	}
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
	return 0 unless $kore->isOpenkoreWalk($route) && $self->_pausesRoutes($now);
	$self->{encounter}->approach->veto($kore->attackApproach($route));
	return 1;
}

sub candidates {
	my ($self, $args, $now) = @_;
	my $kore = $self->{kore};
	my $approach = $self->{encounter}->approach;
	return unless $approach->hasVetoes && @{ $args->{possibleTargets} } && $kore->inGame && $kore->isPlayer($args->{actor})
		&& AI::state() == AI::AUTO;
	unless ($self->_pausesRoutes($now)) {
		$approach->reset;
		return;
	}
	my $from = $kore->me;
	@{ $args->{possibleTargets} } = grep { !$approach->excludes($_, $from) } @{ $args->{possibleTargets} };
	return;
}

sub _pausesRoutes {
	my ($self, $now) = @_;
	my $encounter = $self->{encounter};
	my $state = $encounter->state($now);
	return $encounter->engagedNearby($state) && $encounter->canProtect($state, $now);
}

sub covers {
	my ($self, $state, $skill) = @_;
	return 1 unless $state;
	return 0 unless $self->_onMyWall && !$self->{kore}->walking && !$self->{kore}->walkQueued;
	my $seconds = $self->{encounter}->lockSeconds($skill);
	return $state->{planner}->covers($state, $seconds) ? 1 : 0;
}

sub _onMyWall {
	my ($self) = @_;
	my $me = $self->{kore}->me;
	return scalar grep { $_->{x} == $me->{x} && $_->{y} == $me->{y} } @{ $self->{kore}->myWalls };
}

1;
