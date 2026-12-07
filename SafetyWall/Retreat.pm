package SafetyWall::Retreat;

use strict;
use warnings;

use constant GRACE_SECONDS => 5;

sub new { return bless {}, $_[0] }

sub note {
	my ($self, $map, $cell, $destination, $now) = @_;
	return unless $destination && defined $destination->{x} && defined $destination->{y};
	if (!$self->{from} || $self->{map} ne $map || $now - $self->{last} > GRACE_SECONDS) {
		$self->reset;
		$self->{map} = $map;
		$self->{from} = { %$cell };
	}
	$self->{destination} = { %$destination };
	$self->{last} = $now;
	return;
}

sub acknowledge {
	my ($self, $map, $destination, $now) = @_;
	return unless $self->{from} && $self->{map} eq $map && $now - $self->{last} <= GRACE_SECONDS;
	my $expected = $self->{destination};
	if (!$destination || $destination->{x} != $expected->{x} || $destination->{y} != $expected->{y}) {
		$self->reset;
		return 1;
	}
	$self->{confirmed} = 1;
	$self->{last} = $now;
	return 1;
}

sub interrupted {
	my ($self, $position) = @_;
	my $expected = $self->{destination} or return;
	return if $self->{confirmed} && $position->{x} == $expected->{x} && $position->{y} == $expected->{y};
	$self->reset;
	return 1;
}

sub active {
	my ($self, $map, $cell, $now) = @_;
	return 0 unless $self->{confirmed} && $self->{map} eq $map && $now - $self->{last} <= GRACE_SECONDS;
	return $self->{from}{x} != $cell->{x} || $self->{from}{y} != $cell->{y} ? 1 : 0;
}

sub reset { %{ $_[0] } = (); return }

1;
