package SafetyWall::Planner;

# Where the next Safety Wall goes, or where to step, while a listed monster is
# within reach. Fighting, chasing and healing stay with OpenKore.
#
# The second wall goes on a nearby cell once the current wall has used half
# its hit budget or half its time. This leaves time to cast while limiting how
# long the new wall ages before it is needed. Once the current wall is spent,
# the character only has to step.
#
# Before the monster is engaged (it has neither hit nor been hit), the walls
# go up first, within $PULL_REACH cells of it, and then OpenKore may leave
# them to pull it: a passive monster never comes on its own, and wanders off
# while the character waits farther away. Once engaged, the character goes
# back onto its nearest sound wall.
#
# The pattern decides where the next wall goes:
# - kite: a neighboring cell, the one farthest from the monster;
# - around: a cell within two steps, favoring the water coverage and proximity
#   to the monster;
# - hold: prepare replacements on a fixed strip along a map wall. Without a
#   suitable strip, renew the wall in place once its server unit disappears.
# With wallHug the character only stands along a straight map wall, at least
# $MIN_RUN cells long, with open ground in front (Geometry::hugSide): a
# knockback from the monster (Magnum Break) pushes it into the wall, which the
# server treats as no push at all. The longest such wall nearby is preferred.
# Long locks also wait while the monster stands along the wall line itself,
# the one place it can still push the character from.
#
# A wall that stopped a monster skill is spent at once (the skill drains its
# damage pool). Otherwise a wall is spent once it could no longer take the
# attacks expected during a step, at the current attack rate, plus spareHits
# more, or once it is about to expire. covers() says whether the wall under
# the character also takes a given lock (a cast, plus a Water Ball volley,
# when the character can neither cast nor walk) and, if no wall is ready
# ahead, the cast of one; the plugin skips OpenKore's guarded skills when not.
#
# State: me {x, y}; threat {x, y}; engaged, false while the monster and the
# character have not fought yet (default true); walls [{x, y, level, age,
# attacks, skillAttacks}] (my Safety Walls); poolBase, the Renewal damage pool
# of a wall without its 300 per level (65 * (INT + base level) + max SP);
# meleeDamage and skillDamage, the most a normal attack and a skill of the
# monster deal; walkable and footing, coderefs
# taking (x, y), where standing cells must pass footing; water, the available
# water cells to count when scoring around positions; map, a name for the
# walkable cells, which lets wall lines be remembered; canCast, false when the
# wall cannot be cast now; castSeconds, how long a Safety Wall cast locks the
# character; hits, the attacks a wall can take (default level + 1: every
# attack hits); attackRate, attacks per second received lately.

use strict;
use warnings;

use SafetyWall::Geometry qw(cellDistance pinned hugRun hugStrip withinWallDistance bestCell);

our @PATTERNS = qw(kite around hold);

# A step to a wall up to two cells away, from the click to standing on it,
# with the server's acknowledgment and some slack.
my $STEP_SECONDS = 1.5;
my $STEP_RANGE = 2;
# Room to step along the wall: the cells next to a monster in front of it.
my $MIN_RUN = 3;
my $DEFAULT_HOLD_CELLS = 5;
my $LONG_RUN = 60;
# Skills keep the character from casting a little after they end (Storm Gust
# and Lord of Vermilion 1 s): no new wall meanwhile.
my $AFTER_CAST = 1;
# A cast range of 9 plus three steps back to the walls, which the character
# walks before a monster as fast as 100 ms per cell covers the 9 cells.
my $PULL_REACH = 12;

sub new {
	my ($class, %args) = @_;
	my $pattern = defined $args{pattern} && length $args{pattern} ? $args{pattern} : 'kite';
	die "unknown pattern '$pattern' (use " . join(' or ', @PATTERNS) . ")\n" unless grep { $_ eq $pattern } @PATTERNS;
	my $holdCells = $args{holdCells} // $DEFAULT_HOLD_CELLS;
	my $wallDistance = $args{wallDistance} // 0;
	my $preferWater = $args{preferWater} // 0;
	die "preferWater must be 0 or 1\n" unless $preferWater =~ /^[01]$/;
	die "holdCells must be a positive integer\n" unless $holdCells =~ /^[1-9][0-9]*$/;
	die "wallDistance must be a non-negative integer\n" unless $wallDistance =~ /^[0-9]+$/;
	my $anchor;
	if (defined $args{holdAnchor}) {
		my ($x, $y) = $args{holdAnchor} =~ /^\s*([0-9]+)\s+([0-9]+)\s*$/;
		die "holdAnchor must be two non-negative coordinates (x y)\n" unless defined $y;
		$anchor = {x => 0 + $x, y => 0 + $y};
	}
	return bless {
		pattern      => $pattern,
		dist         => defined $args{dist} ? $args{dist} : 9,
		expiryMargin => defined $args{expiryMargin} ? $args{expiryMargin} : 4,
		spareHits    => defined $args{spareHits} ? $args{spareHits} : 2,
		wallHug      => $args{wallHug} ? 1 : 0,
		holdAnchor   => $anchor,
		holdCells    => $holdCells,
		wallDistance => $wallDistance,
		preferWater  => $preferWater,
		search       => 15,
		runs         => {},
	}, $class;
}

sub decide {
	my ($self, $state) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	return undef unless $threat;
	my $holding = $self->{pattern} eq 'hold' && $state->{holdStrip} && _engaged($state);
	return undef if !$holding && cellDistance($threat, $me) > $self->{dist};
	my ($current) = grep { cellDistance($_, $me) == 0 } @{ $state->{walls} || [] };
	return $self->_decideHold($state, $current) if $self->{pattern} eq 'hold';
	my $standing = $self->_canStand($state, $me);

	if (!$current) {
		my $wall = $self->_ready($state, $self->{search});
		return _engaged($state) ? _action('move', $wall, 'back onto my wall') : undef if $wall;
		my $waterCell = $self->_betterWaterCell($state, $standing);
		return _action('move', $waterCell, 'reach more water') if $waterCell;
		if (!$standing) {
			my $cell = $self->_bestStandingCell($state, sub { $self->_free($state, $_[0]) });
			return _action('move', $cell, 'reach a standing cell') if $cell;
		}
		return $state->{canCast} ? _action('wall', $me, 'wall under me') : undef;
	}

	my $spent = $self->spentReason($current, $state);
	my $ready = $self->_ready($state, $STEP_RANGE);
	my $canPrepare = $state->{canCast} && $self->_halfUsed($current, $state);
	if (!$spent && $standing) {
		return undef if $ready || !$canPrepare || !$self->_holds($current, $state, $state->{castSeconds});
		my $next = $self->_nextCell($state, 1) or return undef;
		return _action('wall', $next, 'next wall, ahead of time');
	}
	# A sound wall without footing (a dry cell, or out of pull reach): a wall
	# with footing nearby, or, before the fight, the way to one farther off.
	if (!$spent) {
		return _action('move', $ready, 'step onto a wall with footing') if $ready;
		my $next = $canPrepare && $self->_holds($current, $state, $state->{castSeconds}) && $self->_nextCell($state, 1);
		return _action('wall', $next, 'a wall with footing') if $next;
		return undef if _engaged($state);
		my $cell = $self->_bestStandingCell($state, sub { $self->_free($state, $_[0]) }) or return undef;
		return _action('move', $cell, 'reach a standing cell');
	}
	my $spare = $ready || $self->_spare($state);
	return _action('move', $spare, "step onto the next wall ($spent)") if $spare;
	my $next = $canPrepare && $self->_nextCell($state, 0) or return undef;
	return _action('wall', $next, "new wall ($spent)");
}

sub holdStrip {
	my ($self, $state) = @_;
	my ($me, $threat, $walkable, $footing) = @$state{qw(me threat walkable footing)};
	my $limit = $self->{holdCells};
	my $minimum = $limit < $MIN_RUN ? $limit : $MIN_RUN;
	if (my $anchor = $self->{holdAnchor}) {
		return [] if !cellDistance($anchor, $threat) || cellDistance($anchor, $threat) > $PULL_REACH;
		return [] unless $walkable->(@$anchor{qw(x y)}) && (!$footing || $footing->(@$anchor{qw(x y)}));
		return [] unless $self->_hasWallDistance($state, $anchor);
		my $strip = hugStrip($anchor, $walkable, $footing, $limit);
		return @$strip >= $minimum ? $strip : [$anchor];
	}
	my $stripAt = sub {
		my ($cell) = @_;
		return [] if cellDistance($cell, $threat) > $PULL_REACH || !_pinned($state, $cell);
		return hugStrip($cell, $walkable, $footing, $limit);
	};
	my $here = $stripAt->($me);
	return $here if @$here >= $minimum;
	return [] if _engaged($state);
	my $seed = bestCell($me, $self->{search}, sub { @{ $stripAt->($_[0]) } >= $minimum });
	return $seed ? $stripAt->($seed) : [];
}

sub _decideHold {
	my ($self, $state, $current) = @_;
	my $strip = $state->{holdStrip} || [];
	my $me = $state->{me};
	my $anchor = $self->{holdAnchor};
	return undef if $anchor && !@$strip;
	if (@$strip) {
		my $inside = _onHoldStrip($state, $me);
		my $ready = $self->_ready($state, $inside ? 1 : $STEP_RANGE);
		if (!_engaged($state) && (!$inside || ($anchor && cellDistance($me, $anchor)))) {
			my ($cell) = grep { $self->_canStand($state, $_) } ($anchor ? ($anchor) : @$strip);
			return _action('move', $cell, 'reach the hold strip') if $cell;
			return undef if $anchor;
		}
		if ($ready) {
			return _action('move', $ready, 'step onto a confirmed wall in the hold strip')
				if !$current || !$self->_canStand($state, $me) || $self->spentReason($current, $state);
			return undef;
		}
		if (!$current && !$inside && $anchor && $state->{canCast}
			&& cellDistance($me, $anchor) <= $STEP_RANGE && $self->_free($state, $anchor)) {
			return _action('wall', $anchor, 'prepare a wall at the hold anchor');
		}
		if ($current && $state->{canCast} && $self->_halfUsed($current, $state)
			&& $self->_lastsThrough($current, $state, ($state->{castSeconds} || 0) + $STEP_SECONDS)) {
			my $next = bestCell($me, 1, sub { cellDistance($_[0], $me) == 1 && $self->_free($state, $_[0]) });
			return _action('wall', $next, 'prepare a wall in the hold strip') if $next;
		}
	} elsif ($self->{wallDistance} && !$self->_canStand($state, $me)) {
		my $ready = $self->_ready($state, $STEP_RANGE);
		return _action('move', $ready, 'step onto a confirmed wall near the map wall') if $ready;
		return undef if _engaged($state);
		my $cell = bestCell($me, $self->{search}, sub { $self->_free($state, $_[0]) });
		return $cell ? _action('move', $cell, 'reach the map wall for hold') : undef;
	}
	return undef if $anchor && !_onHoldStrip($state, $me);
	return undef if $current || !$state->{canCast} || !$state->{walkable}->(@$me{qw(x y)});
	return undef unless $self->_hasWallDistance($state, $me);
	return _action('wall', $me, 'wall under me');
}

# Whether OpenKore may pick the monster as a target: the character has a sound
# wall with footing to stand on, under it or nearby.
sub wallsReady {
	my ($self, $state) = @_;
	my ($current) = grep { cellDistance($_, $state->{me}) == 0 } @{ $state->{walls} || [] };
	return 1 if $current && !$self->spentReason($current, $state) && $self->_canStand($state, $current);
	return $self->_ready($state, $self->{search}) ? 1 : 0;
}

sub spentReason {
	my ($self, $wall, $state) = @_;
	if ($self->{pattern} eq 'hold') {
		my $strip = $state->{holdStrip} || [];
		return 'about to break' if @$strip > 1 && $wall->{attacks} >= $self->_budget($wall, $state) - $self->_reserve($state);
		my $step = @$strip > 1 ? $STEP_SECONDS : 0;
		return $self->_lastsThrough($wall, $state, $step) ? '' : 'about to break';
	}
	return 'took a skill hit' if $wall->{skillAttacks};
	my $budget = $self->_budget($wall, $state);
	return "$wall->{attacks} of $budget attacks taken" if $wall->{attacks} >= $budget - $self->_reserve($state);
	my $left = 5 * $wall->{level} - $wall->{age};
	return sprintf('%.0f s left', $left) if $left <= $STEP_SECONDS + $self->{expiryMargin};
	return '';
}

# True when the character may start a lock of the given length (a cast, plus a
# Water Ball volley): no listed monster in sight, or a wall under the
# character with footing that is not spent by the end of the lock, nor by the
# end of a Safety Wall cast after it when no wall is ready ahead. Distance
# does not matter here: a monster out of reach walks up during a long lock.
sub covers {
	my ($self, $state, $seconds) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	return 1 if !$threat;
	my ($current) = grep { cellDistance($_, $me) == 0 } @{ $state->{walls} || [] };
	return 0 if !$current || !$self->_canStand($state, $me);
	return 0 if $self->{wallHug} && cellDistance($threat, $me) <= 2 && !pinned($me, $threat, $state->{walkable});
	if ($self->{pattern} eq 'hold') {
		return 0 if $self->{wallDistance} && cellDistance($threat, $me) <= 2 && !_pinned($state, $me);
		my $strip = $state->{holdStrip} || [];
		my $renewal = $AFTER_CAST;
		if (@$strip > 1) {
			$renewal += $STEP_SECONDS;
			$renewal += $state->{castSeconds} || 0 unless $self->_ready($state, 1);
		}
		return $self->_lastsThrough($current, $state, $seconds + $renewal);
	}
	$seconds += $state->{castSeconds} || 0 unless $self->_ready($state, $STEP_RANGE);
	return $self->_holds($current, $state, $seconds);
}

sub _engaged {
	my ($state) = @_;
	return defined $state->{engaged} ? $state->{engaged} : 1;
}

# Whether the wall is still not spent after the given seconds at the current
# attack rate.
sub _holds {
	my ($self, $wall, $state, $seconds) = @_;
	$seconds ||= 0;
	return 0 if $self->spentReason($wall, $state);
	my $hitsLeft = $self->_budget($wall, $state) - $wall->{attacks} - $self->_reserve($state);
	return 0 if $hitsLeft < _expectedAttacks($state, $seconds);
	return 5 * $wall->{level} - $wall->{age} - $seconds > $STEP_SECONDS + $self->{expiryMargin} ? 1 : 0;
}

# Whether the wall blocks every attack expected within the given seconds at
# the current attack rate, even if one of them is a skill: enough hits (the
# one that breaks it is still blocked, and a new wall is up well before the
# next attack), enough damage pool, and time.
sub _lastsThrough {
	my ($self, $wall, $state, $seconds) = @_;
	my $attacks = _expectedAttacks($state, $seconds);
	return 0 if $self->_budget($wall, $state) - $wall->{attacks} < $attacks;
	if (defined $state->{poolBase}) {
		my ($melee, $skill) = map { $_ || 0 } @$state{qw(meleeDamage skillDamage)};
		my $pool = 300 * $wall->{level} + $state->{poolBase};
		my $drained = ($wall->{attacks} - ($wall->{skillAttacks} || 0)) * $melee + ($wall->{skillAttacks} || 0) * $skill;
		my $coming = $attacks ? ($attacks - 1) * $melee + $skill : 0;
		return 0 if $pool - $drained - $coming <= 0;
	}
	return 5 * $wall->{level} - $wall->{age} - $seconds > 1 ? 1 : 0;
}

sub _halfUsed {
	my ($self, $wall, $state) = @_;
	return 2 * $wall->{attacks} >= $self->_budget($wall, $state)
		|| 2 * $wall->{age} >= 5 * $wall->{level};
}

sub _budget {
	my ($self, $wall, $state) = @_;
	return defined $state->{hits} ? $state->{hits} : $wall->{level} + 1;
}

sub _reserve {
	my ($self, $state) = @_;
	return _expectedAttacks($state, $STEP_SECONDS) + $self->{spareHits};
}

sub _expectedAttacks {
	my ($state, $seconds) = @_;
	my $expected = ($state->{attackRate} || 0) * $seconds;
	return $expected == int($expected) ? $expected : int($expected) + 1;
}

# My nearest wall within `radius` (not under me nor the monster) that is not
# spent and has footing.
sub _ready {
	my ($self, $state, $radius) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	my ($nearest) = sort { cellDistance($a, $me) <=> cellDistance($b, $me) } grep {
		my $distance = cellDistance($_, $me);
		$distance >= 1 && $distance <= $radius && cellDistance($_, $threat) > 0
			&& !$self->spentReason($_, $state) && $self->_canStand($state, $_)
	} @{ $state->{walls} || [] };
	return $nearest;
}

# For a spent wall: any walkable wall of mine a step away that is not spent.
sub _spare {
	my ($self, $state) = @_;
	my ($me, $threat) = @$state{qw(me threat)};
	my ($spare) = grep {
		my $distance = cellDistance($_, $me);
		$distance >= 1 && $distance <= $STEP_RANGE && cellDistance($_, $threat) > 0
			&& !$self->spentReason($_, $state) && $state->{walkable}->($_->{x}, $_->{y})
	} @{ $state->{walls} || [] };
	return $spare;
}

sub _canStand {
	my ($self, $state, $cell) = @_;
	my ($walkable, $footing) = @$state{qw(walkable footing)};
	return 0 unless $walkable->($cell->{x}, $cell->{y});
	return 0 if $footing && !$footing->($cell->{x}, $cell->{y});
	if ($self->{pattern} eq 'hold') {
		my $strip = $state->{holdStrip} || [];
		return 0 unless $self->_hasWallDistance($state, $cell);
		return _onHoldStrip($state, $cell) && (@$strip == 1 || _pinned($state, $cell)) if @$strip;
		return 0 if $self->{holdAnchor};
		return _engaged($state) || cellDistance($cell, $state->{threat}) <= $PULL_REACH if $self->{wallDistance};
	}
	return 0 if $self->{wallHug} && $self->_run($state, $cell) < $MIN_RUN;
	return 1 if _engaged($state);
	return 0 if cellDistance($cell, $state->{threat}) > $PULL_REACH;
	return 0 if $self->{wallHug} && !pinned($cell, $state->{threat}, $walkable);
	return 1;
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
	return !$threat->{destination} || pinned($cell, $threat->{destination}, $walkable);
}

sub _run {
	my ($self, $state, $cell) = @_;
	my $map = $state->{map};
	return hugRun($cell, $state->{walkable}, $LONG_RUN) unless defined $map;
	my $runs = $self->{runs}{$map} ||= {};
	my $key = "$cell->{x},$cell->{y}";
	$runs->{$key} = hugRun($cell, $state->{walkable}, $LONG_RUN) unless exists $runs->{$key};
	return $runs->{$key};
}

# Search one wall step away before placing the first wall.
sub _betterWaterCell {
	my ($self, $state, $standing) = @_;
	my ($me, $threat, $water) = @$state{qw(me threat water)};
	return undef unless $self->{pattern} eq 'around' && $self->{preferWater} && $water;
	my $cell = bestCell($me, $STEP_RANGE, sub {
		return cellDistance($_[0], $threat) <= $self->{dist} && $self->_free($state, $_[0]);
	}, sub { $self->_aroundScore($state, $_[0]) });
	return $cell if $cell && (!$standing || _waterCount($cell, $water) > _waterCount($me, $water));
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

# The accepted cell to walk to before the first wall: with wallHug along the
# longest map wall nearby, otherwise the nearest.
sub _bestStandingCell {
	my ($self, $state, $accept) = @_;
	my $me = $state->{me};
	my $score = $self->{wallHug} ? sub { 100 * $self->_run($state, $_[0]) - cellDistance($_[0], $me) } : undef;
	return bestCell($me, $self->{search}, $accept, $score);
}

# A standing cell with no wall of mine and no monster on it.
sub _free {
	my ($self, $state, $cell) = @_;
	return 0 if cellDistance($cell, $state->{threat}) == 0;
	return 0 if grep { cellDistance($_, $cell) == 0 } @{ $state->{walls} || [] };
	return $self->_canStand($state, $cell);
}

# Where the next wall goes. Ahead of time only a cell with footing will do.
# For a spent wall a looser one will too (water first, then any walkable
# cell): stepping onto a cell without footing beats staying on a wall that is
# about to break.
sub _nextCell {
	my ($self, $state, $strict) = @_;
	my ($me, $threat, $walkable, $footing) = @$state{qw(me threat walkable footing)};
	my @rules = (sub { $self->_canStand($state, $_[0]) });
	push @rules, sub { $walkable->($_[0]{x}, $_[0]{y}) && (!$footing || $footing->($_[0]{x}, $_[0]{y})) },
		sub { $walkable->($_[0]{x}, $_[0]{y}) } unless $strict;
	my $taken = sub {
		my ($cell) = @_;
		return cellDistance($cell, $threat) == 0 || grep { cellDistance($_, $cell) == 0 } @{ $state->{walls} || [] };
	};
	for my $rule (@rules) {
		my $free = sub { cellDistance($_[0], $me) > 0 && !$taken->($_[0]) && $rule->($_[0]) };
		my $cell = $self->{pattern} eq 'kite'
			? bestCell($me, 1, $free, sub { cellDistance($_[0], $threat) })
			: bestCell($me, $STEP_RANGE, $free, sub { $self->_aroundScore($state, $_[0]) });
		return $cell if $cell;
	}
	return undef;
}

sub _action {
	my ($type, $cell, $reason) = @_;
	return { type => $type, x => $cell->{x}, y => $cell->{y}, reason => $reason };
}

1;
