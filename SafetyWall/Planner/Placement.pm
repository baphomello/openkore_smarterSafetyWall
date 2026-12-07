package SafetyWall::Planner::Placement;

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance pinned hugRun bestCell STEP_RANGE SEARCH_RANGE PULL_REACH);

use constant LONG_RUN => 60;
use constant MIN_WALL_RUN => 3;

sub new {
	my ($class, %args) = @_;
	return bless {
		pattern     => $args{pattern},
		dist        => $args{dist},
		wallHug     => $args{wallHug},
		preferWater => $args{preferWater},
		hold        => $args{hold},
		budget      => $args{budget},
		runs        => {},
	}, $class;
}

sub currentWall {
	my ($self, $state) = @_;
	my ($wall) = grep { cellDistance($_, $state->{me}) == 0 } @{ $state->{walls} || [] };
	return $wall;
}

sub engaged {
	my ($self, $state) = @_;
	return defined $state->{engaged} ? $state->{engaged} : 1;
}

sub ready {
	my ($self, $state, $radius, $filter, $score) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	my ($nearest, $bestScore);
	for my $wall (@{ $state->{walls} || [] }) {
		my $distance = cellDistance($wall, $me);
		next unless $distance >= 1 && $distance <= $radius && cellDistance($wall, $threat) > 0;
		next unless $self->reachable($state, $wall);
		next if $filter && !$filter->($wall);
		next unless $self->{budget}->readyToEnter($wall, $state) && $self->canStand($state, $wall);
		my $value = $score ? $score->($wall) : $distance;
		next if defined $bestScore && $value >= $bestScore;
		($nearest, $bestScore) = ($wall, $value);
	}
	return $nearest;
}

sub spare {
	my ($self, $state) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	my ($spare) = grep {
		my $distance = cellDistance($_, $me);
		$distance >= 1 && $distance <= STEP_RANGE && cellDistance($_, $threat) > 0
			&& $self->{budget}->readyToEnter($_, $state) && $self->reachable($state, $_)
			&& $state->{walkable}->($_->{x}, $_->{y})
			&& (!$state->{landProtected} || !$state->{landProtected}->(@{$_}{qw(x y)}))
	} @{ $state->{walls} || [] };
	return $spare;
}

sub reachable {
	my ($self, $state, $cell) = @_;
	return !$state->{canStep} || $state->{canStep}->($cell, $state->{me});
}

sub canStand {
	my ($self, $state, $cell) = @_;
	my ($walkable, $footing) = @$state{qw(walkable footing)};
	return 0 unless $walkable->($cell->{x}, $cell->{y});
	return 0 if $state->{landProtected} && $state->{landProtected}->(@$cell{qw(x y)});
	return 0 if $footing && !$footing->($cell->{x}, $cell->{y});
	if ($self->{hold}) {
		my $eligible = $self->{hold}->standingRule($state, $cell);
		return $eligible if defined $eligible;
	}
	return 0 if $self->{wallHug} && $self->_run($state, $cell) < MIN_WALL_RUN;
	return 1 if $self->engaged($state);
	return 0 if cellDistance($cell, $state->{threat}) > PULL_REACH;
	return 0 if $self->{wallHug} && !pinned($cell, $state->{threat}, $walkable);
	return 1;
}

sub _run {
	my ($self, $state, $cell) = @_;
	my $map = $state->{map};
	return hugRun($cell, $state->{walkable}, LONG_RUN) unless defined $map;
	my $runs = $self->{runs}{$map} ||= {};
	my $key = "$cell->{x},$cell->{y}";
	$runs->{$key} = hugRun($cell, $state->{walkable}, LONG_RUN) unless exists $runs->{$key};
	return $runs->{$key};
}

sub betterWaterCell {
	my ($self, $state, $standing) = @_;
	my ($me, $threat, $water) = @$state{qw(me threat water)};
	return undef unless $self->{pattern} eq 'around' && $self->{preferWater} && $water;
	my $cell = bestCell($me, STEP_RANGE, sub {
		return cellDistance($_[0], $threat) <= $self->{dist} && $self->free($state, $_[0])
			&& $self->reachable($state, $_[0])
			&& (!$state->{waterConcern} || $water->(@{ $_[0] }{qw(x y)}));
	}, sub { $self->_aroundScore($state, $_[0]) });
	return $cell if $cell && ($state->{waterConcern} || !$standing || _waterCount($cell, $water) > _waterCount($me, $water));
	return undef;
}

sub _waterCount {
	my ($cell, $water) = @_;
	my ($x, $y) = @$cell{qw(x y)};
	my $count = 0;
	for my $dy (-2 .. 2) {
		for my $dx (-2 .. 2) {
			$count++ if $water->($x + $dx, $y + $dy);
		}
	}
	return $count;
}

sub _aroundScore {
	my ($self, $state, $cell) = @_;
	my $distance = 10 * cellDistance($cell, $state->{threat}) + cellDistance($cell, $state->{me});
	return -$distance unless $self->{preferWater} && $state->{water};
	# Within the two-cell search, one more water cell outweighs the distance.
	return 100 * _waterCount($cell, $state->{water}) - $distance;
}

sub bestStandingCell {
	my ($self, $state, $accept) = @_;
	my $me = $state->{me};
	my $score = $self->{wallHug} ? sub { 100 * $self->_run($state, $_[0]) - cellDistance($_[0], $me) } : undef;
	return bestCell($me, SEARCH_RANGE, sub { $accept->($_[0]) && $self->reachable($state, $_[0]) }, $score);
}

sub free {
	my ($self, $state, $cell) = @_;
	return !$self->_taken($state, $cell) && $self->canStand($state, $cell);
}

sub canPrepareFor {
	my ($self, $state, $skill) = @_;
	return 0 unless $self->currentWall($state);
	my $radius = $self->{pattern} eq 'hold' ? 1 : STEP_RANGE;
	my $eligible = sub {
		my ($cell) = @_;
		return 0 if cellDistance($cell, $state->{me}) > $radius;
		return 0 if ($skill // '') eq 'WZ_WATERBALL' && $state->{water}
			&& !$state->{water}->(@$cell{qw(x y)});
		return 1;
	};
	return $self->nextCell($state, 1, $eligible, 1) ? 1 : 0;
}

sub _taken {
	my ($self, $state, $cell) = @_;
	return 1 if cellDistance($cell, $state->{threat}) == 0;
	return 1 if $state->{blocked} && $state->{blocked}->(@$cell{qw(x y)});
	return scalar grep { cellDistance($_, $cell) == 0 } @{ $state->{walls} || [] };
}

sub nextCell {
	my ($self, $state, $strict, $filter, $first) = @_;
	my ($me, $threat, $walkable, $footing) = @$state{qw(me threat walkable footing)};
	my @rules = (sub { $self->canStand($state, $_[0]) });
	push @rules, sub { $walkable->($_[0]{x}, $_[0]{y}) && (!$footing || $footing->($_[0]{x}, $_[0]{y})) },
		sub { $walkable->($_[0]{x}, $_[0]{y}) } unless $strict;
	for my $rule (@rules) {
		my $free = sub {
			return cellDistance($_[0], $me) > 0 && !$self->_taken($state, $_[0])
				&& (!$filter || $filter->($_[0])) && $rule->($_[0]) && $self->reachable($state, $_[0]);
		};
		my $kite = $self->{pattern} eq 'kite';
		my $score = $first ? undef : $kite ? sub { cellDistance($_[0], $threat) }
			: sub { $self->_aroundScore($state, $_[0]) };
		my $cell = bestCell($me, $kite ? 1 : STEP_RANGE, $free, $score);
		return $cell if $cell;
	}
	return undef;
}

sub action {
	my ($self, $type, $cell, $reason) = @_;
	return { type => $type, x => $cell->{x}, y => $cell->{y}, reason => $reason };
}

1;
