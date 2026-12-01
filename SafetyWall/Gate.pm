package SafetyWall::Gate;

use strict;
use warnings;

sub new {
	my ($class, $kore, $encounter) = @_;
	return bless { kore => $kore, encounter => $encounter }, $class;
}

sub useSettings { $_[0]{settings} = $_[1]; return }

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
	return unless $slot && $kore->inGame;
	my $attack = $slot ne 'useSelf_skill';
	my $skill = $kore->configuredSkill($prefix) or return;
	my $guarded = $self->{settings}{guard}{$skill};
	return unless $attack || $guarded;
	my $encounter = $self->{encounter};
	my $state = $encounter->state($now);
	return unless $encounter->engagedNearby($state) && $encounter->canProtect($state, $now);
	my $pending = $encounter->pendingAction($state, $now);
	if (($pending && $pending eq 'move') || ($attack && !$self->_onMyWall)) {
		$args->{return} = 0;
		return;
	}
	return unless $guarded;
	$args->{return} = 0 if ($skill eq 'WZ_WATERBALL' && $state->{dryHere})
		|| !$state->{planner}->covers($state, $encounter->lockSeconds($skill));
	return;
}

sub pausesRoute {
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
