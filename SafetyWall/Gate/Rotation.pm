package SafetyWall::Gate::Rotation;

use strict;
use warnings;

use AI ();

sub new {
	my ($class, $kore, $encounter, $native) = @_;
	return bless { kore => $kore, encounter => $encounter, native => $native }, $class;
}

sub reset { delete @{ $_[0] }{qw(attempt intent selfDenied other)}; return }
sub beginCycle { delete @{ $_[0] }{qw(attempt selfDenied other)}; return }

sub available {
	my ($self, $attack, $prefix, $skill) = @_;
	if ($attack) {
		$self->{attempt}{available}{$prefix} = $skill;
	} else {
		$self->{other} = 1;
	}
	delete $self->{intent};
	return;
}

sub denied {
	my ($self, $attack, $prefix, $skill, $seconds) = @_;
	if ($attack) {
		$self->{attempt}{denied}{$prefix} = { skill => $skill, seconds => $seconds };
	} else {
		$self->{selfDenied}{$skill} = { skill => $skill, seconds => $seconds };
	}
	return;
}

sub deferAttack {
	my ($self, $attack, $prefix, $skill) = @_;
	$self->{kore}->deferNoMethodTimeout($prefix, $skill) if $attack && !$self->{native};
	return;
}

sub attackSent {
	my ($self) = @_;
	$self->available(0);
	return;
}

sub attackFinished {
	my ($self, $target, $now) = @_;
	delete $self->{intent};
	my $attempt = delete $self->{attempt} or return;
	return if $self->{other};
	return unless keys %{ $attempt->{denied} || {} } || keys %{ $self->{selfDenied} || {} };
	return unless $target && (AI::action() // '') eq 'attack';
	my $args = AI::args() || {};
	return unless ($args->{ID} // '') eq ($target->{ID} // '');
	return if ($args->{attackMethod} || {})->{type};
	for my $prefix (keys %{ $attempt->{available} || {} }) {
		my $skill = $attempt->{available}{$prefix};
		next if $self->{kore}->skillOnCooldown($skill);
		next unless $self->{native} || $self->{kore}->attackSlotEligible($prefix, $skill, $target, $args);
		$self->{other} = 1;
		return;
	}
	return unless keys %{ $attempt->{denied} || {} };
	my @locks = map { { %{ $attempt->{denied}{$_} }, attackTarget => $target->{ID} } }
		grep { $self->{native} || $self->{kore}->attackSlotEligible($_, $attempt->{denied}{$_}{skill}, $target, $args) }
		sort keys %{ $attempt->{denied} };
	return unless @locks;
	$self->{intent} = { from => $self->{kore}->me, locks => \@locks, time => $now };
	return;
}

sub finishCycle {
	my ($self, $now) = @_;
	my $denied = $self->{selfDenied} or return;
	return if $self->{other} || $self->{kore}->busy;
	my $action = AI::action() // '';
	return unless $action eq '' || $action eq 'attack';
	return if $action eq 'attack' && ((AI::args() || {})->{attackMethod} || {})->{type};
	my $state = $self->{encounter}->state($now) or return;
	return unless $state->{ownWall} && $self->{encounter}->engagedNearby($state);
	my @locks = values %$denied;
	my $prior = $self->{intent};
	push @locks, grep { defined $_->{attackTarget} } @{ $prior->{locks} }
		if $prior && $now - $prior->{time} <= 1 && $prior->{from}{x} == $state->{me}{x} && $prior->{from}{y} == $state->{me}{y};
	$self->{intent} = { selfThreat => $state->{threat}{id}, from => $state->{me}, locks => \@locks, time => $now };
	return;
}

sub take {
	my ($self, $state, $now) = @_;
	my $intent = delete $self->{intent} or return;
	return unless $state && $state->{ownWall} && $now - $intent->{time} <= 1;
	return unless $state->{me}{x} == $intent->{from}{x} && $state->{me}{y} == $intent->{from}{y};
	my @locks = grep {
		defined $_->{attackTarget}
			? (AI::action() // '') eq 'attack' && ((AI::args() || {})->{ID} // '') eq $_->{attackTarget}
				&& $self->{kore}->monsterPosition($_->{attackTarget})
			: ($state->{threat}{id} // '') eq ($intent->{selfThreat} // '')
	} @{ $intent->{locks} };
	return @locks ? \@locks : undef;
}

1;
