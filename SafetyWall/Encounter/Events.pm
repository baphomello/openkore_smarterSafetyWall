package SafetyWall::Encounter::Events;

use strict;
use warnings;

sub noteRetreat {
	my ($self, $now, $destination) = @_;
	return unless $destination;
	$self->{retreat}->note($self->{kore}->mapName, $self->{kore}->me, $destination, $now);
	$self->_invalidatePlans;
	return;
}

sub retreatStarted {
	my ($self, $destination, $now) = @_;
	$self->_invalidatePlans if $self->{retreat}->acknowledge($self->{kore}->mapName, $destination, $now);
	return;
}

sub canImproveCoverage {
	my ($self, $state, $now, $seconds, $skill) = @_;
	return 1 if $self->pendingAction($state, $now);
	return 0 if $self->{transition}->coolingOff($state, $now);
	my $planner = $state->{planner};
	return 1 if $planner->rotateFor($state, $seconds, $skill);
	return 1 if $self->nextAction($state, $now, 1);
	my $kore = $self->{kore};
	my $level = $kore->wallLevel($self->{settings}{level});
	return 0 unless $kore->canCast($level, 1, $self->{settings}{withoutGemstone});
	return $planner->canPrepareFor($state, $skill);
}

sub recordAttack {
	my ($self, $now, $sourceID, $damage, $isSkill, $luckyDodge, $skillID) = @_;
	return if $isSkill && defined $skillID && $self->{settings}{bypassSkills}{$skillID};
	$self->_invalidatePlans;
	my $nameID = $self->{kore}->monsterNameID($sourceID);
	$self->{timing}->recordAttack($now, $nameID);
	$self->{ledger}->attacked($self->{kore}->me, $damage, $isSkill, $nameID) unless $luckyDodge;
	if ($damage && $damage > 0) {
		my $seen = \$self->{damageSeen}{ $nameID || 0 }{ $isSkill ? 'skill' : 'melee' };
		$$seen = $damage if !$$seen || $damage > $$seen;
	}
	return;
}

sub wallPrevented {
	my ($self) = @_;
	$self->_invalidatePlans if $self->{transition}->abandonWall($self->{kore}->ground->ownWalls);
	return;
}

sub stepPrevented {
	my ($self) = @_;
	my $kore = $self->{kore};
	$self->_invalidatePlans if $self->{transition}->abandonMove($kore->me, $kore->walking);
	return;
}

sub moveInterrupted {
	my ($self, $position, $now) = @_;
	my $step = $self->{transition}->moveInterrupted($position, $now);
	my $retreat = $self->{retreat}->interrupted($position);
	$self->_invalidatePlans if $step || $retreat;
	return;
}

sub wallRejected {
	my ($self, $now, $locationFailure) = @_;
	$self->_invalidatePlans;
	my $action = $self->{transition}->rejectWall($now);
	$self->{kore}->ground->reject($action, $now) if $action && $locationFailure;
	return;
}

1;
