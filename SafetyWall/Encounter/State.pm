package SafetyWall::Encounter::State;

use strict;
use warnings;
use List::Util qw(max);

sub build {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	my $map = $kore->mapName;
	$threat ||= $kore->nearestMonster($self->{settings}{monsters},
		$self->{hold}->preferred($map, $now), $self->{settings}{planner}->distance) or return undef;
	my $profile = $self->{settings}{monsters}{ $threat->{nameID} };
	my $seen = $self->{damageSeen}{ $threat->{nameID} } || {};
	my $water = ($self->{settings}{waterOnly} || $profile->{planner}->prefersWater) ? $kore->water : undef;
	my $me = $kore->me;
	my $walking = $kore->walking;
	my $ground = $kore->ground->inspect($me, $now);
	return {
		planner    => $profile->{planner},
		holdStrip  => scalar $self->{hold}->cellsFor($map, $threat->{id}, $now),
		me         => $me,
		walking    => $walking,
		ownWall    => $ground->{ownWall},
		foreignWall => !$walking && $ground->{foreignWall},
		threat     => $threat,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $self->{ledger}->walls($now),
		blocked    => $ground->{blocked},
		walkable   => $kore->walkable,
		canStep    => sub { $kore->canStep($me, $_[0]) },
		footing    => $self->{settings}{waterOnly} ? $water : undef,
		water      => $water,
		dryHere    => $water && $kore->knownDry($me),
		hits       => $profile->{hits},
		attackRate => $self->{timing}->attackRate($now),
		castSeconds => $self->lockSeconds('MG_SAFETYWALL'),
		placementSeconds => $self->{timing}->wallConfirmationSeconds,
		walkSpeed   => $kore->walkSpeed,
		poolBase    => $kore->wallPoolBase,
		meleeDamage => max(grep { defined } $profile->{damage}, $seen->{melee}),
		skillDamage => max(grep { defined } $profile->{skillDamage}, $seen->{skill}),
	};
}

1;
