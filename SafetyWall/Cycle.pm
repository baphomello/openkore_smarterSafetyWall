package SafetyWall::Cycle;

use strict;
use warnings;

sub new { return bless {}, $_[0] }

sub threats {
	my ($self, $key, $collect) = @_;
	return $self->{threats}{$key} ||= $collect->();
}

sub calculate {
	my ($self, $method, $state) = @_;
	my $threat = $state->{threat};
	my $destination = $threat->{destination} || $threat;
	my $key = join ':', $method, @$threat{qw(id x y engaged)}, @$destination{qw(x y)},
		@{ $state->{me} }{qw(x y)},
		(map { $_ // '' } @$state{qw(walking canCast walkSpeed placementSeconds retreat waterConcern)}),
		map { "$_->{x},$_->{y}" } @{ $state->{holdStrip} || [] };
	$self->{$key} = $state->{planner}->$method($state) unless exists $self->{$key};
	return $self->{$key};
}

1;
