package SafetyWall::Planner::Budget;

use strict;
use warnings;

use constant STEP_SECONDS => 1.5;
use constant AFTER_CAST => 1;

sub new {
	my ($class, %args) = @_;
	return bless {
		holding      => $args{pattern} eq 'hold',
		expiryMargin => $args{expiryMargin} // 4,
		spareHits    => $args{spareHits} // 2,
	}, $class;
}

sub covers {
	my ($self, $wall, $state, $seconds, $replacementReady) = @_;
	if ($self->{holding}) {
		my $renewal = AFTER_CAST;
		if (@{ $state->{holdStrip} || [] } > 1) {
			$renewal += STEP_SECONDS;
			$renewal += $state->{castSeconds} || 0 unless $replacementReady;
		}
		return $self->lastsThrough($wall, $state, $seconds + $renewal);
	}
	$seconds += $state->{castSeconds} || 0 unless $replacementReady;
	return $self->holds($wall, $state, $seconds);
}

sub canPrepareStep {
	my ($self, $wall, $state) = @_;
	my $cast = $state->{castSeconds} || 0;
	return $self->{holding} ? $self->lastsThrough($wall, $state, $cast + STEP_SECONDS)
		: $self->holds($wall, $state, $cast);
}

sub spentReason {
	my ($self, $wall, $state) = @_;
	if ($self->{holding}) {
		my $strip = $state->{holdStrip} || [];
		return 'about to break' if @$strip > 1 && $wall->{attacks} >= $self->_budget($wall, $state) - $self->_reserve($state);
		my $step = @$strip > 1 ? STEP_SECONDS : 0;
		return $self->lastsThrough($wall, $state, $step) ? '' : 'about to break';
	}
	return 'took a skill hit' if $wall->{skillAttacks};
	my $budget = $self->_budget($wall, $state);
	return "$wall->{attacks} of $budget attacks taken" if $wall->{attacks} >= $budget - $self->_reserve($state);
	my $left = 5 * $wall->{level} - $wall->{age};
	return sprintf('%.0f s left', $left) if $left <= STEP_SECONDS + $self->{expiryMargin};
	return '';
}

sub readyToEnter {
	my ($self, $wall, $state) = @_;
	return !$self->spentReason($wall, $state) if $wall->{attacks} || $wall->{inherited} || $wall->{visited};
	return !$self->spentReason($wall, { %$state, attackRate => 0 });
}

sub holds {
	my ($self, $wall, $state, $seconds) = @_;
	$seconds ||= 0;
	return 0 if $self->spentReason($wall, $state);
	my $hitsLeft = $self->_budget($wall, $state) - $wall->{attacks} - $self->_reserve($state);
	return 0 if $hitsLeft < _expectedAttacks($state, $seconds);
	return 5 * $wall->{level} - $wall->{age} - $seconds > STEP_SECONDS + $self->{expiryMargin} ? 1 : 0;
}

sub lastsThrough {
	my ($self, $wall, $state, $seconds) = @_;
	my $attacks = _expectedAttacks($state, $seconds);
	return 0 if $self->_budget($wall, $state) - $wall->{attacks} < $attacks;
	if (defined $state->{poolBase}) {
		my ($melee, $skill) = map { $_ || 0 } @$state{qw(meleeDamage skillDamage)};
		my $pool = 300 * $wall->{level} + $state->{poolBase};
		my $drained = ($wall->{attacks} - ($wall->{skillAttacks} || 0)) * $melee + ($wall->{skillAttacks} || 0) * $skill;
		my $largest = $skill > $melee ? $skill : $melee;
		my $coming = $attacks * $largest;
		return 0 if $pool - $drained - $coming <= 0;
	}
	return 5 * $wall->{level} - $wall->{age} - $seconds > 1 ? 1 : 0;
}

sub halfUsed {
	my ($self, $wall, $state) = @_;
	return 2 * $wall->{attacks} >= $self->_budget($wall, $state)
		|| 2 * $wall->{age} >= 5 * $wall->{level};
}

sub _budget {
	my ($self, $wall, $state) = @_;
	my $budget = defined $state->{hits} ? $state->{hits} : $wall->{level} + 1;
	return defined $wall->{hitLimit} && $wall->{hitLimit} < $budget ? $wall->{hitLimit} : $budget;
}

sub _reserve {
	my ($self, $state) = @_;
	return _expectedAttacks($state, STEP_SECONDS) + $self->{spareHits};
}

sub _expectedAttacks {
	my ($state, $seconds) = @_;
	my $expected = ($state->{attackRate} || 0) * $seconds;
	return $expected == int($expected) ? $expected : int($expected) + 1;
}

1;
