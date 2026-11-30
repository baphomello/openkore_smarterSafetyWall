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
	my $engaged = grep { $monster->{$_} } qw(dmgToYou missedYou dmgFromYou missedFromYou castOnToYou);
	my $threat = {
		%$position, id => $monster->{ID}, nameID => $monster->{nameID}, engaged => $engaged ? 1 : 0,
		distance => Utils::blockDistance($me || $char->position, $position),
	};
	$threat->{destination} = { %{ $monster->{pos_to} } } if $monster->{pos_to};
	return $threat;
}

sub nearestMonster {
	my ($self, $ids, $preferred, $limit) = @_;
	my $me = $char->position;
	my ($best, $bestPriority);
	for my $monster (@{ $monstersList->getItems }) {
		next unless $ids->{ $monster->{nameID} };
		my $threat = $self->monsterThreat($monster, $me) or next;
		my $inRange = $threat->{distance} <= $limit;
		my $held = defined $preferred && $preferred eq $threat->{id} && ($inRange || $threat->{engaged});
		my $priority = 2 * ($threat->{engaged} && ($inRange || $held) ? 1 : 0) + ($held ? 1 : 0);
		if (!$best || $priority > $bestPriority || ($priority == $bestPriority && $threat->{distance} < $best->{distance})) {
			($best, $bestPriority) = ($threat, $priority);
		}
	}
	return $best;
}

sub monsterNameID {
	my ($self, $ID) = @_;
	my $monster = defined $ID && $monstersList->getByID($ID) or return undef;
	return $monster->{nameID};
}

1;
