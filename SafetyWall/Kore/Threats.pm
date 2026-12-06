package SafetyWall::Kore::Threats;

use strict;
use warnings;

use Exporter 'import';
use Globals qw($char $monstersList);
use Utils ();

our @EXPORT_OK = qw(monsterThreat nearestMonster monsterNameID);

sub monsterThreat {
	my ($self, $monster, $me) = @_;
	return if $monster->{dead};
	my $position = $monster->position or return;
	my $attacking = grep { $monster->{$_} } qw(dmgToYou missedYou castOnToYou);
	my $engaged = $attacking || $monster->{dmgFromYou} || $monster->{missedFromYou};
	my $threat = {
		%$position, id => $monster->{ID}, nameID => $monster->{nameID}, engaged => $engaged ? 1 : 0,
		attacking => $attacking ? 1 : 0,
		distance => Utils::blockDistance($me || $char->position, $position),
	};
	$threat->{destination} = { %{ $monster->{pos_to} } } if $monster->{pos_to};
	return $threat;
}

sub nearestMonster {
	my ($self, $ids, $preferred, $limit) = @_;
	my $me = $char->position;
	my ($best, $bestPriority);
	my @engaged;
	for my $monster (@{ $monstersList->getItems }) {
		my $listed = defined $monster->{nameID} && $ids->{ $monster->{nameID} };
		next unless $listed || grep { $monster->{$_} } qw(dmgToYou missedYou castOnToYou);
		my $threat = $self->monsterThreat($monster, $me) or next;
		my $inRange = $threat->{distance} <= $limit;
		my $held = defined $preferred && $preferred eq $threat->{id} && ($inRange || $threat->{engaged});
		push @engaged, $threat if $threat->{attacking} && ($inRange || $held || $threat->{distance} <= 2);
		next unless $listed;
		my $priority = 4 * ($threat->{attacking} && ($inRange || $held) ? 1 : 0)
			+ 2 * ($threat->{engaged} && ($inRange || $held) ? 1 : 0) + ($held ? 1 : 0);
		if (!$best || $priority > $bestPriority || ($priority == $bestPriority && $threat->{distance} < $best->{distance})) {
			($best, $bestPriority) = ($threat, $priority);
		}
	}
	return wantarray ? ($best, \@engaged) : $best;
}

sub monsterNameID {
	my ($self, $ID) = @_;
	my $monster = defined $ID && $monstersList->getByID($ID) or return undef;
	return $monster->{nameID};
}

1;
