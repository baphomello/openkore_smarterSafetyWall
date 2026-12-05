package SafetyWall::Gate::Rotation;

use strict;
use warnings;

use AI ();

sub new {
	my ($class, $kore, $encounter) = @_;
	return bless { kore => $kore, encounter => $encounter }, $class;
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
		next unless $self->{kore}->attackSlotEligible($prefix, $skill, $target, $args);
		$self->{other} = 1;
		return;
	}
	return unless keys %{ $attempt->{denied} || {} };
	my @locks = map { $attempt->{denied}{$_} }
		grep { $self->{kore}->attackSlotEligible($_, $attempt->{denied}{$_}{skill}, $target, $args) }
		sort keys %{ $attempt->{denied} };
	return unless @locks;
	$self->{intent} = { target => $target->{ID}, from => $self->{kore}->me, locks => \@locks, time => $now };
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
	push @locks, @{ $self->{intent}{locks} } if $self->{intent}
		&& ($self->{intent}{target} // '') eq ($state->{threat}{id} // '');
	$self->{intent} = { target => $state->{threat}{id}, from => $state->{me}, locks => \@locks, time => $now };
	return;
}

sub take {
	my ($self, $state, $now) = @_;
	my $intent = delete $self->{intent} or return;
	return unless $state && $state->{ownWall} && $now - $intent->{time} <= 1;
	return unless ($state->{threat}{id} // '') eq ($intent->{target} // '');
	return unless $state->{me}{x} == $intent->{from}{x} && $state->{me}{y} == $intent->{from}{y};
	return $intent->{locks};
}

1;
