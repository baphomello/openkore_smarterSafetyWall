package MvpTactician::Model::RunningAverage;

use strict;
use warnings;

use Carp qw(croak);
use List::Util qw(sum);
use Scalar::Util qw(looks_like_number);

# Mean of the most recent samples. The trackers use it to learn timings
# (cast durations, attack intervals, damage per hit) from what the server
# actually sends, instead of trusting per-server formulas.

sub new {
	my ($class, %args) = @_;
	my $capacity = $args{capacity};
	croak 'capacity must be a positive integer'
		unless defined $capacity && $capacity =~ /^\d+$/ && $capacity > 0;
	return bless { capacity => $capacity, samples => [] }, $class;
}

sub add {
	my ($self, $value) = @_;
	croak 'value must be a number' unless looks_like_number($value);
	my $samples = $self->{samples};
	push @{$samples}, $value;
	shift @{$samples} while @{$samples} > $self->{capacity};
	return $self;
}

sub count {
	my ($self) = @_;
	return scalar @{ $self->{samples} };
}

sub mean {
	my ($self) = @_;
	my $samples = $self->{samples};
	return undef unless @{$samples};
	return sum(@{$samples}) / @{$samples};
}

1;
