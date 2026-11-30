package SafetyWall::Ledger;

# How long each of my Safety Walls has been up and how many attacks it has
# taken. The server never says when a wall blocks a hit (a blocked hit and a
# dodge arrive as the same zero-damage packet), so every zero-damage attack
# received while standing on a wall counts against it. Damage that lands
# while on a wall is ranged or magic, which the wall does not stop.
#
# A monster skill the wall stops (Mammonite, Magnum Break...) hits much harder
# than a normal attack and drains the wall's damage pool (Renewal) in one go,
# so skill attacks are counted on their own.
#
# Times are passed in, so the ledger never reads a clock.

use strict;
use warnings;

sub new {
	my ($class) = @_;
	return bless { walls => {} }, $class;
}

# $current: [{id, x, y, level}], every wall of mine that is up now.
sub sync {
	my ($self, $current, $now) = @_;
	my %up = map { $_->{id} => 1 } @$current;
	delete @{ $self->{walls} }{ grep { !$up{$_} } keys %{ $self->{walls} } };
	$self->{walls}{ $_->{id} } ||= { %$_, placedAt => $now, attacks => 0, skillAttacks => 0 } for @$current;
	return;
}

sub attacked {
	my ($self, $cell, $damage, $isSkill) = @_;
	return if $damage;
	my ($wall) = grep { $_->{x} == $cell->{x} && $_->{y} == $cell->{y} } values %{ $self->{walls} } or return;
	$wall->{attacks}++;
	$wall->{skillAttacks}++ if $isSkill;
	return;
}

# [{id, x, y, level, age, attacks, skillAttacks}] for every wall up.
sub walls {
	my ($self, $now) = @_;
	return [ map { { %$_, age => $now - $_->{placedAt} } } values %{ $self->{walls} } ];
}

1;
