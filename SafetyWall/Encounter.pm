package SafetyWall::Encounter;

use strict;
use warnings;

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
	}, $class;
}

sub reset {
	my ($self) = @_;
	$self->{timing}->resetLock;
	$self->mapChanged;
	return;
}

sub mapChanged {
	my ($self) = @_;
	delete $self->{nextUnavailableNotice};
	$self->{hold} = SafetyWall::HoldState->new;
	$self->{kore}->castLock->reset;
	$self->{transition} = SafetyWall::Transition->new;
	return;
}

sub sync {
	my ($self, $now) = @_;
	my $kore = $self->{kore};
	$self->{timing}->sampleLock($kore->lockingSkill, $now);
	$self->{ledger}->sync($kore->myWalls, $now);
	return;
}

sub lockSeconds {
	my ($self, $skill) = @_;
	return $self->{timing}->lockSeconds($skill);
}

# Keep separate maxima for normal attacks and skills from each listed monster.
sub recordAttack {
	my ($self, $now, $sourceID, $damage, $isSkill) = @_;
	$self->{timing}->recordAttack($now);
	$self->{ledger}->attacked($self->{kore}->me, $damage, $isSkill);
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
	my ($self, $state, $now) = @_;
	return undef if $self->pendingAction($state, $now) || $self->{transition}->coolingOff($now);
	my $kore = $self->{kore};
	my $level = $kore->wallLevel($self->{settings}{level});
	$state->{canCast} = $kore->canCast($level);
	my $action = $state->{planner}->decide($state) or return undef;
	# An uncovered approach only helps if we can put up a wall after moving.
	return undef if $action->{type} eq 'move' && !$state->{canCast}
		&& !grep { $_->{x} == $action->{x} && $_->{y} == $action->{y} } @{ $state->{walls} };
	$action->{level} = $level if $action->{type} eq 'wall';
	return $action;
}

sub canProtect {
	my ($self, $state, $now) = @_;
	return 1 if $self->pendingAction($state, $now) || $state->{planner}->currentWallReady($state);
	my $kore = $self->{kore};
	return 0 if $kore->busy && !$kore->openkoreWalkOnTop;
	return $self->nextAction($state, $now) ? 1 : 0;
}

# Called when the idle planner has returned no action.
sub shouldReportUnavailable {
	my ($self, $state, $now) = @_;
	return 0 if $now < ($self->{nextUnavailableNotice} || 0);
	return 0 unless $self->engagedNearby($state);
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
	$self->{transition}->start($action, $state, $now);
	return;
}

sub wallRejected {
	my ($self, $now) = @_;
	$self->{transition}->rejectWall($now);
	return;
}

sub _nearestThreat {
	my ($self, $now, $map) = @_;
	my $preferred = $self->{hold}->preferred($map, $now);
	return $self->{kore}->nearestMonster($self->{settings}{monsters}, $preferred, $self->{settings}{planner}->distance);
}

sub updateHold {
	my ($self, $state, $now) = @_;
	return $self->{hold}->update($state, $now);
}

sub state {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	my $map = $kore->mapName;
	$threat ||= $self->_nearestThreat($now, $map) or return undef;
	my $profile = $self->{settings}{monsters}{ $threat->{nameID} };
	my $water = ($self->{settings}{waterOnly} || $profile->{planner}->prefersWater) ? $kore->water : undef;
	return {
		planner    => $profile->{planner},
		holdStrip  => scalar $self->{hold}->cellsFor($map, $threat->{id}, $now),
		me         => $kore->me,
		walking    => $kore->walking,
		threat     => $threat,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $self->{ledger}->walls($now),
		walkable   => $kore->walkable,
		footing    => $self->{settings}{waterOnly} ? $water : undef,
		water      => $water,
		hits       => $profile->{hits},
		attackRate => $self->{timing}->attackRate($now),
		castSeconds => $self->lockSeconds('MG_SAFETYWALL'),
		poolBase    => $kore->wallPoolBase,
		meleeDamage => _most($profile->{damage}, $self->{damageSeen}{ $threat->{nameID} }{melee}),
		skillDamage => _most($profile->{skillDamage}, $self->{damageSeen}{ $threat->{nameID} }{skill}),
	};
}

sub _most {
	my ($best) = sort { $b <=> $a } grep { defined } @_;
	return $best;
}

1;
