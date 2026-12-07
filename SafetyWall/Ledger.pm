package SafetyWall::Ledger;

use strict;
use warnings;

use constant INHERITED_AGE_PER_LEVEL => 2.5;

sub new {
	my ($class) = @_;
	return bless { walls => {} }, $class;
}

sub sync {
	my ($self, $current, $now, %options) = @_;
	my %up = map { $_->{id} => 1 } @$current;
	delete @{ $self->{walls} }{ grep { !$up{$_} } keys %{ $self->{walls} } };
	for my $wall (@$current) {
		my $occupied = $options{occupied} && $wall->{x} == $options{occupied}{x}
			&& $wall->{y} == $options{occupied}{y};
		if (my $observed = $self->{walls}{ $wall->{id} }) {
			$observed->{level} = $wall->{level} if $wall->{level};
			$observed->{visited} = 1 if $occupied;
			next;
		}
		my $level = $wall->{level} || ($options{missingLevel} && $options{missingLevel}->($wall)) || 1;
		$self->{walls}{ $wall->{id} } = { %$wall, level => $level, firstSeen => $now,
			inherited => $options{inherited}, visited => $occupied ? 1 : 0, attacks => 0, skillAttacks => 0 };
	}
	return;
}

sub attacked {
	my ($self, $cell, $damage, $isSkill, $monsterID) = @_;
	return if $damage;
	my ($wall) = grep { $_->{x} == $cell->{x} && $_->{y} == $cell->{y} } values %{ $self->{walls} } or return;
	$wall->{attacks}++;
	$wall->{skillAttacks}++ if $isSkill;
	$wall->{attackTypes}{ $monsterID || 0 } = 1;
	return;
}

sub walls {
	my ($self, $now) = @_;
	return [ map {
		my $priorAge = $_->{inherited} ? INHERITED_AGE_PER_LEVEL * $_->{level} : 0;
		+{ %$_, age => $now - $_->{firstSeen} + $priorAge }
	} values %{ $self->{walls} } ];
}

1;
