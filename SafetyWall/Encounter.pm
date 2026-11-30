package SafetyWall::Encounter;

use strict;
use warnings;

use SafetyWall::Ledger;
use SafetyWall::Timing;

sub new {
	my ($class, $kore, $settings) = @_;
	return bless {
		kore     => $kore,
		settings => $settings,
		ledger   => SafetyWall::Ledger->new,
		timing   => SafetyWall::Timing->new,
	}, $class;
}

sub reset {
	my ($self) = @_;
	$self->{timing}->resetLock;
	$self->clearHold;
	return;
}

sub clearHold {
	delete $_[0]{hold};
	return;
}

sub sync {
	my ($self, $now) = @_;
	my $kore = $self->{kore};
	$self->{timing}->sampleLock($kore->lockingSkill, $now);
	$self->{ledger}->sync($kore->myWalls, $now);
	return;
}

sub lockSeconds {
	my ($self, $skill) = @_;
	return $self->{timing}->lockSeconds($skill);
}

# Keep separate maxima for normal attacks and skills from each listed monster.
sub recordAttack {
	my ($self, $now, $sourceID, $damage, $isSkill) = @_;
	$self->{timing}->recordAttack($now);
	$self->{ledger}->attacked($self->{kore}->me, $damage, $isSkill);
	my $nameID = $damage && $damage > 0 && $self->{kore}->monsterNameID($sourceID);
	if ($nameID && $self->{settings}{monsters}{$nameID}) {
		my $seen = \$self->{damageSeen}{$nameID}{ $isSkill ? 'skill' : 'melee' };
		$$seen = $damage if !$$seen || $damage > $$seen;
	}
	return;
}

sub engagedNearby {
	my ($self) = @_;
	my $threat = $self->_nearestThreat;
	return 0 unless $threat && $threat->{engaged};
	return 1 if $threat->{distance} <= $self->{settings}{planner}->distance;
	my $hold = $self->{hold};
	return $hold && $hold->{id} eq $threat->{id} && $hold->{map} eq $self->{kore}->mapName ? 1 : 0;
}

sub _nearestThreat {
	my ($self) = @_;
	my $hold = $self->{hold};
	my $preferred = $hold && $hold->{map} eq $self->{kore}->mapName ? $hold->{id} : undef;
	return $self->{kore}->nearestMonster($self->{settings}{monsters}, $preferred, $self->{settings}{planner}->distance);
}

sub updateHold {
	my ($self, $state) = @_;
	my $selected;
	delete $self->{hold} unless $state && $state->{holdStrip};
	return unless $state && $state->{planner}->pattern eq 'hold';
	unless ($state->{holdStrip}) {
		return if $state->{threat}{distance} > $state->{planner}->distance;
		my $strip = $state->{planner}->holdStrip($state);
		return unless @$strip;
		$self->{hold} = { id => $state->{threat}{id}, map => $state->{map}, cells => $strip,
			starting => $state->{planner}->hasHoldAnchor ? 1 : 0 };
		$state->{holdStrip} = $strip;
		$selected = $strip;
	}
	my $hold = $self->{hold};
	if ($hold->{starting}) {
		my ($anchor) = @{ $hold->{cells} };
		my $me = $state->{me};
		if ($me->{x} == $anchor->{x} && $me->{y} == $anchor->{y} && !$self->{kore}->walking) {
			$hold->{starting} = 0;
			$state->{holdStrip} = $hold->{cells};
		} else {
			$state->{holdStrip} = [$anchor];
		}
	}
	return $selected;
}

sub state {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	$threat ||= $self->_nearestThreat or return undef;
	my $profile = $self->{settings}{monsters}{ $threat->{nameID} };
	my $map = $kore->mapName;
	my $hold = $self->{hold};
	my $strip;
	if ($hold && $hold->{id} eq $threat->{id} && $hold->{map} eq $map) {
		$strip = $hold->{starting} ? [$hold->{cells}[0]] : $hold->{cells};
	}
	my $water = ($self->{settings}{waterOnly} || $profile->{planner}->prefersWater) ? $kore->water : undef;
	return {
		planner    => $profile->{planner},
		holdStrip  => $strip,
		me         => $kore->me,
		threat     => $threat,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $self->{ledger}->walls($now),
		walkable   => $kore->walkable,
		footing    => $self->{settings}{waterOnly} ? $water : undef,
		water      => $water,
		hits       => $profile->{hits},
		attackRate => $self->{timing}->attackRate($now),
		castSeconds => $self->lockSeconds('MG_SAFETYWALL'),
		poolBase    => $kore->wallPoolBase,
		meleeDamage => _most($profile->{damage}, $self->{damageSeen}{ $threat->{nameID} }{melee}),
		skillDamage => _most($profile->{skillDamage}, $self->{damageSeen}{ $threat->{nameID} }{skill}),
	};
}

sub _most {
	my ($best) = sort { $b <=> $a } grep { defined } @_;
	return $best;
}

1;
