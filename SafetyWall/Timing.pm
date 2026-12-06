package SafetyWall::Timing;

use strict;
use warnings;
use List::Util qw(max);

use constant LOCK_SAMPLES => 8;
use constant UNKNOWN_LOCK => 4;
use constant MAX_LOCK => 10;
use constant RATE_WINDOW => 5;

sub new {
	my ($class) = @_;
	return bless { attackTimes => [], locks => {} }, $class;
}

sub recordAttack {
	my ($self, $now, $monsterID) = @_;
	my $times = $self->{attackTimes};
	_pruneAttacks($times, $now);
	push @$times, $now;
	$self->{attackTypes}{ $monsterID || 0 } = $now;
	$self->recentAttackTypes($now);
	return;
}

sub resetEncounter {
	my ($self) = @_;
	delete $self->{lock};
	@{ $self->{attackTimes} } = ();
	delete $self->{attackTypes};
	return;
}

sub sampleLock {
	my ($self, $skill, $now) = @_;
	my $lock = $self->{lock};
	return if $lock && $skill && $lock->{skill} eq $skill;
	if ($lock) {
		delete $self->{lock};
		my $seconds = $now - $lock->{start};
		if ($seconds <= MAX_LOCK) {
			my $samples = $self->{locks}{ $lock->{skill} } ||= [];
			push @$samples, $seconds;
			shift @$samples while @$samples > LOCK_SAMPLES;
		}
	}
	$self->{lock} = { skill => $skill, start => $now } if $skill;
	return;
}

sub discardLock {
	my ($self, $skill) = @_;
	delete $self->{lock} if defined $skill && $self->{lock} && $self->{lock}{skill} eq $skill;
	return;
}

sub lockSeconds {
	my ($self, $skill) = @_;
	my $samples = $self->{locks}{$skill} or return UNKNOWN_LOCK;
	return max(@$samples);
}

sub recordWallConfirmation {
	my ($self, $seconds) = @_;
	return if !defined $seconds || $seconds < 0 || $seconds > MAX_LOCK;
	my $samples = $self->{wallConfirmations} ||= [];
	push @$samples, $seconds;
	shift @$samples while @$samples > LOCK_SAMPLES;
	return;
}

sub wallConfirmationSeconds {
	my ($self) = @_;
	my $samples = $self->{wallConfirmations};
	return $samples && @$samples ? max(@$samples) : $self->lockSeconds('MG_SAFETYWALL');
}

sub attackRate {
	my ($self, $now) = @_;
	my $times = $self->{attackTimes};
	_pruneAttacks($times, $now);
	return @$times / RATE_WINDOW;
}

sub recentAttackTypes {
	my ($self, $now) = @_;
	my $types = $self->{attackTypes} || {};
	delete @$types{grep { $now - $types->{$_} > RATE_WINDOW } keys %$types};
	return keys %$types;
}

sub _pruneAttacks {
	my ($times, $now) = @_;
	shift @$times while @$times && $now - $times->[0] > RATE_WINDOW;
	return;
}

1;
