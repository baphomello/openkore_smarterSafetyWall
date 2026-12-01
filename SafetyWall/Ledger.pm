package SafetyWall::Ledger;

# An ordinary zero-damage result may be a blocked hit or a dodge, so the
# ledger conservatively counts both on the standing cell. The encounter
# filters explicit Lucky Dodge packets before they reach this ledger.
#
# A monster skill the wall stops (Mammonite, Magnum Break...) hits much harder
# than a normal attack and drains the wall's damage pool (Renewal) in one go,
# so skill attacks are counted on their own.
#
# Times are passed in, so the ledger never reads a clock.

use strict;
use warnings;

use constant INHERITED_AGE_PER_LEVEL => 2.5;

sub new {
	my ($class) = @_;
	return bless { walls => {} }, $class;
}

# $current: [{id, x, y, level}], every wall of mine that is up now.
sub sync {
	my ($self, $current, $now, %options) = @_;
	my %up = map { $_->{id} => 1 } @$current;
	delete @{ $self->{walls} }{ grep { !$up{$_} } keys %{ $self->{walls} } };
	for my $wall (@$current) {
		if (my $observed = $self->{walls}{ $wall->{id} }) {
			$observed->{level} = $wall->{level} if $wall->{level};
			next;
		}
		my $level = $wall->{level} || ($options{missingLevel} && $options{missingLevel}->($wall)) || 1;
		$self->{walls}{ $wall->{id} } = { %$wall, level => $level, firstSeen => $now,
			inherited => $options{inherited}, attacks => 0, skillAttacks => 0 };
	}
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
	return [ map {
		my $priorAge = $_->{inherited} ? INHERITED_AGE_PER_LEVEL * $_->{level} : 0;
		+{ %$_, age => $now - $_->{firstSeen} + $priorAge }
	} values %{ $self->{walls} } ];
}

1;
