package SafetyWall::Timing;

use strict;
use warnings;

use constant LOCK_SAMPLES => 8;
use constant UNKNOWN_LOCK => 4;
# Discard interrupted observations such as a cast left open on a map change.
use constant MAX_LOCK => 10;
use constant RATE_WINDOW => 5;

sub new {
	my ($class) = @_;
	return bless { attackTimes => [], locks => {} }, $class;
}

sub recordAttack {
	my ($self, $now) = @_;
	my $times = $self->{attackTimes};
	_pruneAttacks($times, $now);
	push @$times, $now;
	return;
}

sub resetLock {
	delete $_[0]{lock};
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

sub lockSeconds {
	my ($self, $skill) = @_;
	my $samples = $self->{locks}{$skill} or return UNKNOWN_LOCK;
	my ($longest) = sort { $b <=> $a } @$samples;
	return $longest;
}

sub attackRate {
	my ($self, $now) = @_;
	my $times = $self->{attackTimes};
	_pruneAttacks($times, $now);
	return @$times / RATE_WINDOW;
}

sub _pruneAttacks {
	my ($times, $now) = @_;
	shift @$times while @$times && $now - $times->[0] > RATE_WINDOW;
	return;
}

1;
