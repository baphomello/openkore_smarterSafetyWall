package SafetyWall::Timing;

use strict;
use warnings;
use List::Util qw(max);

use constant LOCK_SAMPLES => 8;
use constant UNKNOWN_LOCK => 4;
use constant MAX_LOCK => 10;
use constant RATE_WINDOW => 5;

sub new {
	my ($class, $minimums) = @_;
	return bless { attackTimes => [], locks => {}, minimums => $minimums || {} }, $class;
}

sub useMinimums { $_[0]{minimums} = $_[1] || {}; return }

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
	my ($self, $skill, $now, $postDelay) = @_;
	my $lock = $self->{lock};
	$skill = $lock->{skill} if !$skill && $lock && $lock->{confirmed} && $postDelay;
	if ($lock && $skill && $lock->{skill} eq $skill) {
		$lock->{seen} = 1;
		return;
	}
	$self->_finishLock($now) if $lock;
	$self->{lock} = { skill => $skill, start => $now, seen => 1 } if $skill;
	return;
}

sub confirmLock {
	my ($self, $skill, $seconds, $now) = @_;
	return unless defined $skill && defined $seconds && $seconds >= 0;
	my $lock = $self->{lock};
	if ($lock && $lock->{skill} eq $skill) {
		$lock->{confirmed} = 1;
		$lock->{minimum} = max($lock->{minimum} || 0, $seconds);
		$lock->{start} = $now - $seconds if defined $now && $now - $seconds < $lock->{start};
	} elsif (defined $now) {
		$self->_finishLock($now - $seconds) if $lock;
		$self->{lock} = { skill => $skill, start => $now - $seconds, minimum => $seconds, confirmed => 1 };
	} else {
		$self->_recordLock($skill, $seconds);
	}
	return;
}

sub _finishLock {
	my ($self, $now) = @_;
	my $lock = $self->{lock} or return;
	my $seconds = $lock->{seen} ? $now - $lock->{start} : $self->lockSeconds($lock->{skill});
	delete $self->{lock};
	$self->_recordLock($lock->{skill}, max($seconds, $lock->{minimum} || 0))
		if $seconds <= MAX_LOCK || $lock->{confirmed};
	return;
}

sub _recordLock {
	my ($self, $skill, $seconds) = @_;
	my $samples = $self->{locks}{$skill} ||= [];
	push @$samples, $seconds;
	shift @$samples while @$samples > LOCK_SAMPLES;
	return;
}

sub discardLock {
	my ($self, $skill) = @_;
	delete $self->{lock} if defined $skill && $self->{lock} && $self->{lock}{skill} eq $skill;
	return;
}

sub lockSeconds {
	my ($self, $skill) = @_;
	my $minimum = $self->{minimums}{$skill};
	my $samples = $self->{locks}{$skill};
	my $known = $self->{lock} && $self->{lock}{skill} eq $skill ? $self->{lock}{minimum} : undef;
	my $base = $samples && @$samples ? max(@$samples) : defined $minimum ? $minimum : UNKNOWN_LOCK;
	return max($base, defined $minimum ? $minimum : (), defined $known ? $known : ());
}

sub recordWallConfirmation {
	my ($self, $seconds) = @_;
	return if !defined $seconds || $seconds < 0;
	my $samples = $self->{wallConfirmations} ||= [];
	push @$samples, $seconds;
	shift @$samples while @$samples > LOCK_SAMPLES;
	return;
}

sub wallConfirmationSeconds {
	my ($self) = @_;
	my $samples = $self->{wallConfirmations};
	return $self->lockSeconds('MG_SAFETYWALL') unless $samples && @$samples;
	my $minimum = $self->{minimums}{MG_SAFETYWALL};
	return max(@$samples, defined $minimum ? $minimum : ());
}

sub attackRate {
	my ($self, $now) = @_;
	my $times = $self->{attackTimes};
	_pruneAttacks($times, $now);
	return 0 unless @$times;
	my $observed = max(1, $now - $times->[0]);
	return @$times / $observed;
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
