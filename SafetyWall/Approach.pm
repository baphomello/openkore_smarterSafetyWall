package SafetyWall::Approach;

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance STEP_RANGE);

sub new {
	my ($class, $kore) = @_;
	return bless { kore => $kore, blocked => {}, order => 0 }, $class;
}

sub reset {
	my ($self) = @_;
	$self->{blocked} = {};
	$self->{order} = 0;
	return;
}
sub hasVetoes { return scalar keys %{ $_[0]{blocked} } }

sub veto {
	my ($self, $attack) = @_;
	return unless $attack;
	my ($id, $cell) = @$attack{qw(id cell)};
	my $kore = $self->{kore};
	my $target = $kore->monsterPosition($id) or return;
	my $from = $kore->me;
	my $order = $self->excludes($id, $from) ? $self->{blocked}{$id}{order} : ++$self->{order};
	my $distance = $cell ? cellDistance($cell, $from) : 0;
	$self->{blocked}{$id} = {
		from => $from, target => { %$target }, order => $order,
		cell => $distance && $distance <= STEP_RANGE ? { %$cell } : undef,
	};
	return;
}

sub excludes {
	my ($self, $id, $from) = @_;
	my $veto = $self->{blocked}{$id} or return 0;
	my $target = $self->{kore}->monsterPosition($id);
	return 1 if $target && (!cellDistance($veto->{from}, $from) || $self->{kore}->walking)
		&& !cellDistance($veto->{target}, $target);
	delete $self->{blocked}{$id};
	return 0;
}

sub action {
	my ($self, $state) = @_;
	my $from = $state->{me};
	my @ids = grep { $self->excludes($_, $from) } keys %{ $self->{blocked} };
	my @routes = sort { $a->{order} <=> $b->{order} } @{ $self->{blocked} }{@ids};
	for my $route (@routes) {
		my $cell = $route->{cell} or next;
		next unless $self->{kore}->canStep($from, $cell);
		my $action = $state->{planner}->protectApproach($state, $cell);
		return $action if $action;
	}
	return undef;
}

1;
