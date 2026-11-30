package SafetyWall::HoldState;

use strict;
use warnings;

use constant VISIBILITY_GRACE => 2;

sub new { return bless {}, $_[0] }

sub preferred {
	my ($self, $map, $now) = @_;
	my $hold = $self->_selection($map, $now);
	return $hold && $hold->{id};
}

sub cellsFor {
	my ($self, $map, $id, $now) = @_;
	my $hold = $self->_selection($map, $now);
	return unless $hold && $hold->{id} eq $id;
	return $hold->{starting} ? [$hold->{cells}[0]] : $hold->{cells};
}

sub update {
	my ($self, $state, $now) = @_;
	return unless $state && $state->{planner}->pattern eq 'hold';
	my $threat = $state->{threat};
	my $hold = $self->_selection($state->{map}, $now);
	my $selected;
	unless ($state->{holdStrip}) {
		# An idle bystander must not overwrite the strip during a brief disappearance.
		return if $hold && !$state->{engaged};
		return if $threat->{distance} > $state->{planner}->distance;
		$selected = $state->{planner}->holdStrip($state);
		return unless @$selected;
		$hold = $self->{selection} = { id => $threat->{id}, map => $state->{map}, cells => $selected,
			starting => $state->{planner}->hasHoldAnchor ? 1 : 0 };
	}
	$hold->{lastSeen} = $now;
	if ($hold->{starting}) {
		my ($anchor) = @{ $hold->{cells} };
		my $me = $state->{me};
		$hold->{starting} = 0 if $me->{x} == $anchor->{x} && $me->{y} == $anchor->{y} && !$state->{walking};
	}
	$state->{holdStrip} = $self->cellsFor($state->{map}, $threat->{id}, $now);
	return $selected;
}

sub _selection {
	my ($self, $map, $now) = @_;
	my $hold = $self->{selection} or return;
	if ($hold->{map} ne $map || $now - $hold->{lastSeen} > VISIBILITY_GRACE) {
		delete $self->{selection};
		return;
	}
	return $hold;
}

1;
