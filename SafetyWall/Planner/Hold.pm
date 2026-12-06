package SafetyWall::Planner::Hold;

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance pinned pinnedNearby hugStrip withinWallDistance bestCell
	STEP_RANGE SEARCH_RANGE PULL_REACH);
use SafetyWall::Planner::Budget ();

use constant MIN_STRIP => 3;
use constant DEFAULT_CELLS => 5;

sub new {
	my ($class, %args) = @_;
	my $limit = $args{holdCells} // DEFAULT_CELLS;
	my $distance = $args{wallDistance} // 0;
	die "holdCells must be a positive integer\n" unless $limit =~ /^[1-9][0-9]*$/;
	die "wallDistance must be a non-negative integer\n" unless $distance =~ /^[0-9]+$/;

	my $anchor;
	if (defined $args{holdAnchor}) {
		my ($x, $y) = $args{holdAnchor} =~ /^\s*([0-9]+)\s+([0-9]+)\s*$/;
		die "holdAnchor must be two non-negative coordinates (x y)\n" unless defined $y;
		$anchor = { x => 0 + $x, y => 0 + $y };
	}
	return bless { holdAnchor => $anchor, holdCells => $limit, wallDistance => $distance }, $class;
}

sub hasAnchor {
	return defined $_[0]{holdAnchor};
}

# An undef allows ordinary placement checks to decide on a stationary hold.
sub standingRule {
	my ($self, $state, $cell) = @_;
	my $strip = $state->{holdStrip} || [];
	return 0 unless $self->_hasWallDistance($state, $cell);
	return _onHoldStrip($state, $cell) && (@$strip == 1 || _pinned($state, $cell)) if @$strip;
	return 0 if $self->{holdAnchor};
	return ($state->{engaged} // 1) || cellDistance($cell, $state->{threat}) <= PULL_REACH
		if $self->{wallDistance};
	return undef;
}

sub permitsLongCast {
	my ($self, $state) = @_;
	return !$self->{wallDistance} || pinnedNearby($state->{me}, $state->{threats} || [$state->{threat}], $state->{walkable});
}

sub strip {
	my ($self, $state, $placement) = @_;
	my ($me, $threat, $walkable, $footing) = @$state{qw(me threat walkable footing)};
	my $limit = $self->{holdCells};
	my $minimum = $limit < MIN_STRIP ? $limit : MIN_STRIP;
	if (my $anchor = $self->{holdAnchor}) {
		return [] if !cellDistance($anchor, $threat) || cellDistance($anchor, $threat) > PULL_REACH;
		return [] unless $walkable->(@$anchor{qw(x y)}) && (!$footing || $footing->(@$anchor{qw(x y)}));
		return [] unless $self->_hasWallDistance($state, $anchor);
		my $strip = hugStrip($anchor, $walkable, $footing, $limit);
		return @$strip >= $minimum ? $strip : [$anchor];
	}
	my $stripAt = sub {
		my ($cell) = @_;
		return [] if cellDistance($cell, $threat) > PULL_REACH || !_pinned($state, $cell);
		return hugStrip($cell, $walkable, $footing, $limit);
	};
	my $here = $stripAt->($me);
	return $here if @$here >= $minimum;
	return [] if $placement->engaged($state);
	my $seed = bestCell($me, SEARCH_RANGE, sub { @{ $stripAt->($_[0]) } >= $minimum });
	return $seed ? $stripAt->($seed) : [];
}

sub decide {
	my ($self, $state, $current, $placement, $budget) = @_;
	my $strip = $state->{holdStrip} || [];
	my $me = $state->{me};
	my $anchor = $self->{holdAnchor};
	return undef if $anchor && !@$strip;
	if (@$strip) {
		my $inside = _onHoldStrip($state, $me);
		my $ready = $state->{noRecoveryWall} ? undef : $placement->ready($state, $inside ? 1 : STEP_RANGE);
		if (!$placement->engaged($state) && (!$inside || ($anchor && cellDistance($me, $anchor)))) {
			my ($cell) = grep { $placement->canStand($state, $_) && $placement->reachable($state, $_) } ($anchor ? ($anchor) : @$strip);
			return $placement->action('move', $cell, 'reach the hold strip') if $cell;
			return undef if $anchor;
		}
		if ($ready) {
			return $placement->action('move', $ready, 'step onto a confirmed wall in the hold strip')
				if !$current || !$placement->canStand($state, $me) || $budget->spentReason($current, $state);
			return undef;
		}
		if (!$current && !$inside && $anchor && $state->{canCast}
			&& cellDistance($me, $anchor) <= STEP_RANGE && $placement->free($state, $anchor)
			&& $placement->reachable($state, $anchor)) {
			return $placement->action('wall', $anchor, 'prepare a wall at the hold anchor');
		}
		if ($current && $state->{canCast} && $budget->halfUsed($current, $state)
			&& $budget->lastsThrough($current, $state, ($state->{castSeconds} || 0) + SafetyWall::Planner::Budget::STEP_SECONDS)) {
			my $next = bestCell($me, 1, sub { cellDistance($_[0], $me) == 1 && $placement->free($state, $_[0]) && $placement->reachable($state, $_[0]) });
			return $placement->action('wall', $next, 'prepare a wall in the hold strip') if $next;
		}
	} elsif ($self->{wallDistance} && !$placement->canStand($state, $me)) {
		my $ready = $state->{noRecoveryWall} ? undef : $placement->ready($state, STEP_RANGE);
		return $placement->action('move', $ready, 'step onto a confirmed wall near the map wall') if $ready;
		return undef if $placement->engaged($state);
		my $cell = bestCell($me, SEARCH_RANGE, sub { $placement->free($state, $_[0]) && $placement->reachable($state, $_[0]) });
		return $cell ? $placement->action('move', $cell, 'reach the map wall for hold') : undef;
	}
	return undef if $anchor && !_onHoldStrip($state, $me);
	return undef if $current || !$state->{canCast};
	if (!$placement->free($state, $me)) {
		my $next = @$strip && bestCell($me, 1, sub { $placement->free($state, $_[0]) && $placement->reachable($state, $_[0]) });
		return $next ? $placement->action('wall', $next, 'prepare a free wall in the hold strip') : undef;
	}
	return $placement->action('wall', $me, 'wall under me');
}

sub _hasWallDistance {
	my ($self, $state, $cell) = @_;
	return !$self->{wallDistance} || withinWallDistance($cell, $state->{walkable}, $self->{wallDistance});
}

sub _onHoldStrip {
	my ($state, $cell) = @_;
	return scalar grep { !cellDistance($_, $cell) } @{ $state->{holdStrip} || [] };
}

sub _pinned {
	my ($state, $cell) = @_;
	my ($threat, $walkable) = @$state{qw(threat walkable)};
	return 0 unless pinned($cell, $threat, $walkable);
	return 0 if $threat->{destination} && !pinned($cell, $threat->{destination}, $walkable);
	return pinnedNearby($cell, $state->{threats} || [$threat], $walkable);
}

1;
