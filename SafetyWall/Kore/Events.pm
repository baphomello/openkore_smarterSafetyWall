package SafetyWall::Kore::Events;

use strict;
use warnings;

use AI ();
use Exporter 'import';
use SafetyWall::Kore::Ground ();

our @EXPORT_OK = qw(groundHooks movementHooks);

sub groundHooks {
	my ($kore, $encounter, $clock) = @_;
	my $observe = sub { $encounter->observeWalls($clock->()) if $kore->inGame };
	return (
		['packet_areaSpell', sub {
			my $packet = $_[1];
			$observe->() if ($packet->{type} // 0) == SafetyWall::Kore::Ground::SAFETY_WALL_UNIT()
				&& $kore->targetsMe($packet->{sourceID});
		}],
		(map { [$_, sub { $observe->() if !$_[1]{return} && AI::state() != AI::AUTO }] }
			qw(packet/area_spell_multiple2 packet/area_spell_multiple3)),
	);
}

sub movementHooks {
	my ($kore, $encounter, $clock) = @_;
	return (
		['packet/character_moves', sub {
			return if $_[1]{return} || !$kore->inGame;
			my $now = $clock->();
			my $destination = $kore->moveDestination;
			$encounter->moveStarted($destination, $now);
			$encounter->retreatStarted($destination, $now);
		}],
		['packet/actor_movement_interrupted', sub {
			my $packet = $_[1];
			$encounter->moveInterrupted($packet, $clock->())
				if !$packet->{return} && $kore->inGame && $kore->targetsMe($packet->{ID});
		}],
	);
}

1;
