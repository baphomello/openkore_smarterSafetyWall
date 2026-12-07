package SafetyWall::Planner;

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance pinnedNearby STEP_RANGE SEARCH_RANGE);
use SafetyWall::Planner::Budget;
use SafetyWall::Planner::Hold;
use SafetyWall::Planner::Placement;
use SafetyWall::Planner::Recovery;

our @PATTERNS = qw(kite around hold);

sub new {
	my ($class, %args) = @_;
	my $pattern = defined $args{pattern} && length $args{pattern} ? $args{pattern} : 'kite';
	die "unknown pattern '$pattern' (use " . join(' or ', @PATTERNS) . ")\n"
		unless grep { $_ eq $pattern } @PATTERNS;
	my $preferWater = $args{preferWater} // 0;
	die "preferWater must be 0 or 1\n" unless $preferWater =~ /^[01]$/;
	my $recovery = SafetyWall::Planner::Recovery->new($args{recovery});

	my $hold = SafetyWall::Planner::Hold->new(%args);
	my $budget = SafetyWall::Planner::Budget->new(%args, pattern => $pattern);
	my $self = bless {
		pattern     => $pattern,
		dist        => $args{dist} // 9,
		wallHug     => $args{wallHug} ? 1 : 0,
		preferWater => $preferWater,
		recovery    => $recovery,
		hold        => $hold,
		budget      => $budget,
	}, $class;
	$self->{placement} = SafetyWall::Planner::Placement->new(
		pattern => $pattern, dist => $self->{dist}, wallHug => $self->{wallHug},
		preferWater => $preferWater, budget => $budget, hold => $pattern eq 'hold' ? $hold : undef,
	);
	return $self;
}

sub pattern { return $_[0]{pattern} }
sub distance { return $_[0]{dist} }
sub wallHug { return $_[0]{wallHug} }
sub prefersWater { return $_[0]{preferWater} }
sub hasHoldAnchor { return $_[0]{hold}->hasAnchor }
sub canPrepareFor { my $self = shift; return $self->{placement}->canPrepareFor(@_) }

sub holdStrip {
	my ($self, $state) = @_;
	return $self->{hold}->strip($state, $self->{placement});
}

sub covers {
	my ($self, $state, $seconds) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	return 1 unless $threat;
	my $placement = $self->{placement};
	my $wall = $placement->currentWall($state) or return 0;
	return 0 unless $placement->canStand($state, $me);
	return 0 if $self->{wallHug} && !pinnedNearby($me, $state->{threats} || [$threat], $state->{walkable});
	my $replacement;
	if ($self->{pattern} eq 'hold') {
		return 0 unless $self->{hold}->permitsLongCast($state);
		$replacement = $placement->ready($state, 1) if @{ $state->{holdStrip} || [] } > 1;
	} else {
		$replacement = $placement->ready($state, STEP_RANGE);
	}
	return $self->{budget}->covers($wall, $state, $seconds, $replacement);
}

sub currentWallReady {
	my ($self, $state) = @_;
	my $placement = $self->{placement};
	my $current = $placement->currentWall($state);
	return $current && !$self->{budget}->spentReason($current, $state) && $placement->canStand($state, $current) ? 1 : 0;
}

sub wallsReady {
	my ($self, $state) = @_;
	return $self->currentWallReady($state) || $self->{placement}->ready($state, SEARCH_RANGE) ? 1 : 0;
}

sub rotateFor {
	my ($self, $state, $seconds, $skill) = @_;
	return undef if $self->covers($state, $seconds);
	my $placement = $self->{placement};
	return undef unless $placement->currentWall($state);
	my $radius = $self->{pattern} eq 'hold' ? 1 : STEP_RANGE;
	return undef if $self->{pattern} eq 'hold' && @{ $state->{holdStrip} || [] } < 2;
	my @walls = map { { %$_, age => $_->{age} + SafetyWall::Planner::Budget::STEP_SECONDS } } @{ $state->{walls} };
	my $wall = $placement->ready($state, $radius, sub {
		my ($candidate) = @_;
		return 0 if ($skill // '') eq 'WZ_WATERBALL' && $state->{water} && !$state->{water}->(@$candidate{qw(x y)});
		return $self->covers({ %$state, me => $candidate, walls => \@walls }, $seconds);
	});
	return $wall ? $placement->action('move', $wall, 'use the confirmed wall for a guarded skill') : undef;
}

sub protectApproach {
	my ($self, $state, $cell) = @_;
	my ($placement, $budget) = @$self{qw(placement budget)};
	my $hold = $self->{pattern} eq 'hold';
	my $radius = $self->{pattern} eq 'around' ? STEP_RANGE : 1;
	return undef if cellDistance($state->{me}, $cell) > $radius
		|| cellDistance($state->{threat}, $cell) > $self->{dist};
	return undef unless $placement->reachable($state, $cell);
	return undef if $hold && !@{ $state->{holdStrip} || [] };
	my $current = $placement->currentWall($state) or return undef;
	my $ready = $placement->ready($state, $radius, sub { !cellDistance($_[0], $cell) });
	return $placement->action('move', $ready, 'step onto a confirmed approach wall') if $ready;
	return undef unless $state->{canCast} && $placement->free($state, $cell) && $budget->halfUsed($current, $state);
	return $budget->canPrepareStep($current, $state)
		? $placement->action('wall', $cell, 'prepare a wall at the attack position') : undef;
}

sub decide {
	my ($self, $state) = @_;
	my ($placement, $budget) = @$self{qw(placement budget)};
	my ($me, $threat) = @$state{qw(me threat)};
	return undef unless $threat;
	my $current = $placement->currentWall($state);
	my $displaced = !$current && $placement->engaged($state)
		&& (@{ $state->{walls} || [] } || $state->{recentDisplacement});
	my $holding = $self->{pattern} eq 'hold' && $state->{holdStrip} && $placement->engaged($state);
	return undef if !$holding && !$displaced && !$state->{recentDisplacement}
		&& cellDistance($threat, $me) > $self->{dist};
	if ($state->{landProtected} && $state->{landProtected}->(@$me{qw(x y)})) {
		return $self->{recovery}->choose($state, $placement)
			|| $self->{recovery}->leaveProtectedLand($state, $placement);
	}
	if ($displaced) {
		my $recovery = $self->{recovery}->choose($state, $placement);
		return $recovery if $recovery;
		return undef if $state->{retreat};
		$state = { %$state, noRecoveryWall => 1 };
	}
	if ($current && $state->{waterConcern}) {
		my $recovery = $self->_recoverWaterConcern($state, $current);
		return $recovery if $recovery;
	}
	return $self->{hold}->decide($state, $current, $placement, $budget) if $self->{pattern} eq 'hold';
	my $standing = $placement->canStand($state, $me);

	if (!$current) {
		my $wall = $state->{noRecoveryWall} ? undef : $placement->ready($state, SEARCH_RANGE);
		return $placement->engaged($state) ? $placement->action('move', $wall, 'back onto my wall') : undef if $wall;
		my $waterCell = $placement->betterWaterCell($state, $standing);
		return $placement->action('move', $waterCell, 'reach more water') if $waterCell;
		if (!$placement->free($state, $me)) {
			my $cell = $placement->bestStandingCell($state, sub { $placement->free($state, $_[0]) });
			return $cell ? $placement->action('move', $cell, 'reach a standing cell') : undef;
		}
		return $state->{canCast} ? $placement->action('wall', $me, 'wall under me') : undef;
	}

	my $spent = $budget->spentReason($current, $state);
	my $ready = $placement->ready($state, STEP_RANGE);
	my $canPrepare = $state->{canCast} && $budget->halfUsed($current, $state);
	if (!$spent && $standing) {
		return undef if $ready || !$canPrepare || !$budget->holds($current, $state, $state->{castSeconds});
		my $next = $placement->nextCell($state, 1) or return undef;
		return $placement->action('wall', $next, 'next wall, ahead of time');
	}
	# A sound wall without footing (a dry cell, or out of pull reach): a wall
	# with footing nearby, or, before the fight, the way to one farther off.
	if (!$spent) {
		return $placement->action('move', $ready, 'step onto a wall with footing') if $ready;
		my $next = $canPrepare && $budget->holds($current, $state, $state->{castSeconds}) && $placement->nextCell($state, 1);
		return $placement->action('wall', $next, 'a wall with footing') if $next;
		return undef if $placement->engaged($state);
		my $cell = $placement->bestStandingCell($state, sub { $placement->free($state, $_[0]) }) or return undef;
		return $placement->action('move', $cell, 'reach a standing cell');
	}
	my $spare = $ready || $placement->spare($state);
	return $placement->action('move', $spare, "step onto the next wall ($spent)") if $spare;
	my $next = $canPrepare && $placement->nextCell($state, 0) or return undef;
	return $placement->action('wall', $next, "new wall ($spent)");
}

sub _recoverWaterConcern {
	my ($self, $state, $current) = @_;
	my ($placement, $budget) = @$self{qw(placement budget)};
	my $hold = $self->{pattern} eq 'hold';
	my $radius = $hold ? 1 : STEP_RANGE;
	my $wet = sub {
		return cellDistance($_[0], $state->{me}) <= $radius && $state->{water}->(@{ $_[0] }{qw(x y)});
	};
	my $ready = $placement->ready($state, $radius, $wet);
	return $placement->action('move', $ready, 'step onto another water cell') if $ready;
	return undef unless $state->{canCast};
	my $next = $budget->canPrepareStep($current, $state) && $placement->nextCell($state, 1, $wet);
	return $next ? $placement->action('wall', $next, 'water checks failed on the current cell') : undef;
}

1;
