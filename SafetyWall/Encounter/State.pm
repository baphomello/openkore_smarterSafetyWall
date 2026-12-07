package SafetyWall::Encounter::State;

use strict;
use warnings;
use List::Util qw(max min);

use constant RECENT_PROTECTION_SECONDS => 5;

sub build {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	my $map = $kore->mapName;
	my $me = $kore->me;
	my $preferred = $self->{hold}->preferred($map, $now);
	my $distance = $self->{settings}{planner}->distance;
	my $collect = sub { return [ $kore->nearestMonster($self->{settings}{monsters}, $preferred, $distance) ] };
	my $key = join ':', $map, (defined $preferred ? unpack('H*', $preferred) : ''), @$me{qw(x y)}, $distance;
	my ($selected, $engaged) = @{ $self->{cycle} ? $self->{cycle}->threats($key, $collect) : $collect->() };
	$threat ||= $selected or return undef;
	my $profile = $self->{settings}{monsters}{ $threat->{nameID} };
	my %ids;
	my @threats = grep { !$ids{ $_->{id} }++ } ($threat, @$engaged);
	my %types = map { ($_->{nameID} || 0) => 1 } ($threat, @$engaged);
	$types{$_} = 1 for $self->{timing}->recentAttackTypes($now);
	my $water = ($self->{settings}{waterOnly} || $profile->{planner}->prefersWater) ? $kore->water->preference($now) : undef;
	my $walking = $kore->walking;
	my $ground = $kore->ground->inspect($me, $now);
	my $landProtected = $ground->{landProtected};
	my $walls = $self->{ledger}->walls($now);
	my %observed = %types;
	for my $wall (@$walls) {
		my %sources = (%types, %{ $wall->{attackTypes} || {} });
		$observed{$_} = 1 for keys %{ $wall->{attackTypes} || {} };
		my @limits = map {
			my $source = $self->{settings}{monsters}{$_};
			$source && defined $source->{hits} ? $source->{hits} : $wall->{level} + 1;
		} keys %sources;
		$wall->{hitLimit} = min(@limits) if @limits;
	}
	my (@melee, @skills);
	for my $id (keys %observed) {
		my $source = $self->{settings}{monsters}{$id} || {};
		my $seen = $self->{damageSeen}{$id} || {};
		push @melee, $source->{damage}, $seen->{melee};
		push @skills, $source->{skillDamage}, $seen->{skill};
	}
	my $state = {
		planner    => $profile->{planner},
		holdStrip  => scalar $self->{hold}->cellsFor($map, $threat->{id}, $now),
		me         => $me,
		walking    => $walking,
		retreat    => $self->{retreat}->active($map, $me, $now),
		ownWall    => $ground->{ownWall} && !$landProtected->(@$me{qw(x y)}),
		foreignWall => !$walking && $ground->{foreignWall},
		threat     => $threat,
		threats    => \@threats,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $walls,
		blocked    => $ground->{blocked},
		landProtected => $landProtected,
		walkable   => $kore->walkable,
		canStep    => sub { $kore->canStep($_[1] || $me, $_[0]) },
		footing    => $self->{settings}{waterOnly} ? $kore->water->footing : undef,
		water      => $water,
		waterConcern => $water && $kore->water->concerned($me, $now),
		hits       => $profile->{hits},
		attackRate => $self->{timing}->attackRate($now),
		castSeconds => $self->lockSeconds('MG_SAFETYWALL'),
		placementSeconds => $self->{timing}->wallConfirmationSeconds,
		walkSpeed   => $kore->walkSpeed,
		poolBase    => $kore->wallPoolBase,
		meleeDamage => max(grep { defined } @melee),
		skillDamage => max(grep { defined } @skills),
	};
	my $last = $self->{lastProtected};
	$state->{recentDisplacement} = $last && $last->{map} eq $map && $last->{id} eq $threat->{id}
		&& $now - $last->{time} <= RECENT_PROTECTION_SECONDS && ($last->{x} != $me->{x} || $last->{y} != $me->{y});
	return $state;
}

sub rememberProtection {
	my ($self, $state, $now) = @_;
	$self->{retreat}->reset if $state->{retreat} && $state->{ownWall};
	return unless $state->{ownWall} && $state->{engaged} && !$state->{recentDisplacement};
	$self->{lastProtected} = { map => $state->{map}, id => $state->{threat}{id}, time => $now, %{ $state->{me} } };
	return;
}

1;
