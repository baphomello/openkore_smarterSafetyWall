package SafetyWall::Plugin;

# Composition root: reads safetyWall.txt, keeps the ledger in step with the
# server, runs the planner on each AI cycle while a listed monster is close,
# and holds back OpenKore where acting would outrun the walls.

use strict;
use warnings;

use Time::HiRes qw(time);

use FileParsers qw(parseConfigFile);
use Globals qw($accountID %config);
use Log qw(message error);
use Plugins;

use SafetyWall::Kore;
use SafetyWall::Ledger;
use SafetyWall::Planner;

# Below the server's own skill delays, so pacing never adds lag.
my $DECISION_INTERVAL = 0.15;
# Locks remembered for the worst case.
my $LOCK_SAMPLES = 8;
# A full Water Ball volley with its cast takes under 4 s; anything far longer
# was not tracked through (a death, a map change) and would freeze the walls.
my $LONGEST_LOCK = 10;
my $UNKNOWN_LOCK = 4;
# Seconds of attacks behind the current attack rate.
my $RATE_WINDOW = 5;

# Whether the character may start Lord of Vermilion now (or no listed monster
# is in sight): standing still on its wall, no walk pending, and the wall
# outlasting the cast (Planner::covers). For an eventMacro automacro casting
# outside OpenKore's blocks: "Eval $SafetyWall::Plugin::wallCovers". A queued
# cast is checked again before it starts (_holdPosition), since a macro runs
# a moment after its condition held.
our $wallCovers = 1;

sub new {
	my ($class, %args) = @_;
	return bless {
		name         => $args{name},
		settingsFile => $args{settingsFile},
		kore         => SafetyWall::Kore->new,
		ledger       => SafetyWall::Ledger->new,
		planner      => undef,
		monsters     => {},
		guard        => {},
		hookIds      => undef,
		lastTick     => 0,
		attackTimes  => [],
		lock         => undef,
		locks        => {},
	}, $class;
}

sub load {
	my ($self) = @_;
	$self->_loadSettings or return;
	$self->{hookIds} = Plugins::addHooks(
		['AI_pre', sub { $self->_onAI }],
		['route_before_move', sub { $self->_onRouteStep($_[1]) }],
		['packet_attack', sub { $self->_onAttack(@{ $_[1] }{qw(sourceID targetID dmg)}) }],
		['packet/skill_use', sub {
			my $packet = $_[1];
			$self->{kore}->noteSkillDamage($packet);
			$self->_onAttack(@$packet{qw(sourceID targetID damage)}, 1);
		}],
		['packet_skillfail', sub { $self->_onSkillFailed($_[1]) }],
		['checkMonsterAutoAttack', sub { $self->_onAutoAttackCheck($_[1]) }],
		['checkSelfCondition', sub { $self->_onSelfConditionCheck($_[1]) }],
		['Network::Receive::map_changed', sub { delete $self->{hold} }],
	);
	return;
}

sub unload {
	my ($self) = @_;
	Plugins::delHooks($self->{hookIds}) if $self->{hookIds};
	$self->{hookIds} = undef;
	return;
}

sub _loadSettings {
	my ($self) = @_;
	my %settings;
	if (!eval { parseConfigFile($self->{settingsFile}, \%settings); 1 }) {
		error sprintf("[%s] Cannot read %s; the plugin stays off.\n", $self->{name}, $self->{settingsFile});
		return 0;
	}
	for (values %settings) { $_ = undef if defined $_ && $_ eq '' }
	my %options = (dist => $settings{distance}, expiryMargin => $settings{secondsBeforeExpiry},
		spareHits => $settings{spareHits}, wallHug => $settings{wallHug});
	my ($default, %monsters);
	my $ok = eval {
		$default = SafetyWall::Planner->new(%options, pattern => $settings{pattern});
		for (my $i = 0; exists $settings{"monster_$i"}; $i++) {
			my $id = $settings{"monster_$i"};
			my $pattern = $settings{"monster_${i}_pattern"};
			my $hits = $settings{"monster_${i}_hits"};
			die "monster $id: hits must be a positive integer\n" if defined $hits && $hits !~ /^[1-9][0-9]*$/;
			my %overrides = map { $_ => $settings{"monster_${i}_$_"} } qw(wallDistance holdCells holdAnchor preferWater);
			my $planner = $default;
			if (grep { defined } ($pattern, values %overrides)) {
				$planner = eval { SafetyWall::Planner->new(%options, %overrides, pattern => $pattern // $settings{pattern}) };
			}
			die "monster $id: $@" unless $planner;
			$monsters{$id} = {
				planner     => $planner,
				hits        => $hits,
				damage      => $settings{"monster_${i}_damage"},
				skillDamage => $settings{"monster_${i}_skillDamage"},
			};
		}
		1;
	};
	if (!$ok) {
		error sprintf("[%s] %s: %s", $self->{name}, $self->{settingsFile}, $@);
		return 0;
	}
	$self->{planner} = $default;
	$self->{monsters} = \%monsters;
	$self->{guard}{$_} = 1 for split /\s*,\s*/, defined $settings{guard} ? $settings{guard} : 'WZ_WATERBALL';
	$self->{level} = $settings{level};
	$self->{waterOnly} = scalar grep { $_ eq 'water' } split /\s*,\s*/, $settings{footing} || '';
	message sprintf("[%s] %d monster(s), default pattern %s%s, guarding %s\n", $self->{name}, scalar keys %{ $self->{monsters} },
		$self->{planner}{pattern}, ($self->{waterOnly} ? ', water' : '') . ($self->{planner}{wallHug} ? ', wall hug' : ''), join(', ', sort keys %{ $self->{guard} })), 'info';
	return 1;
}

# Damage that lands from a listed monster also tells how hard it hits the
# walls: the most seen, normal attacks and skills apart.
sub _onAttack {
	my ($self, $sourceID, $targetID, $damage, $isSkill) = @_;
	return unless defined $targetID && $targetID eq $accountID && $self->{kore}->inGame;
	push @{ $self->{attackTimes} }, time;
	$self->{ledger}->attacked($self->{kore}->me, $damage, $isSkill);
	my $nameID = $damage && $damage > 0 && $self->{kore}->monsterNameID($sourceID);
	if ($nameID && $self->{monsters}{$nameID}) {
		my $seen = \$self->{damageSeen}{$nameID}{ $isSkill ? 'skill' : 'melee' };
		$$seen = $damage if !$$seen || $damage > $$seen;
	}
	return;
}

sub _onSkillFailed {
	my ($self, $args) = @_;
	my $cell = $self->{kore}->noteSkillFailed($args->{skillID}, $args->{cause}) or return;
	message sprintf("[%s] (%d, %d) is not water for the server; walls avoid it now\n", $self->{name}, $cell->{x}, $cell->{y}), 'info';
	return;
}

# OpenKore picks a listed monster within reach as a target only once the
# character has a sound wall to stand on, so the first hit never comes before
# the first wall. When no wall can be cast (no SP or gems) OpenKore is left
# alone rather than stalled.
sub _onAutoAttackCheck {
	my ($self, $args) = @_;
	my $kore = $self->{kore};
	my $monster = $args->{monster};
	return unless $self->{planner} && $self->{monsters}{ $monster->{nameID} } && $kore->inGame;
	my $threat = $kore->monsterThreat($monster) or return;
	return if $threat->{distance} > $self->{planner}{dist};
	my $state = $self->_state(time, $threat) or return;
	return if $state->{planner}->wallsReady($state);
	return unless $kore->canCast($kore->wallLevel($self->{level}));
	$args->{return} = 0;
	return;
}

# With a listed monster in sight:
# - no skill while the character walks: casting stops the walk, so a cast
#   during the step to a new wall would leave it on the old one;
# - attack and combo skills only from a wall, but for the pull: before the
#   monster is engaged OpenKore may leave the walls to reach it;
# - a guarded skill (Water Ball by default) locks the character until its cast
#   (and a Water Ball volley) ends, so OpenKore may use one from its attack,
#   combo or self-skill blocks only when the wall underneath holds out through
#   such a lock and the step after it; otherwise the block is skipped and the
#   planner moves on to a new wall. Before the monster is engaged there is no
#   attack to outlast, and a pull may share the skill (Cold Bolt 1 to pull,
#   Cold Bolt 10 to fight).
sub _onSelfConditionCheck {
	my ($self, $args) = @_;
	my $prefix = $args->{prefix} || '';
	return unless $self->{planner} && $prefix =~ /^(?:attackSkillSlot|attackComboSlot|useSelf_skill)_\d+$/ && $self->{kore}->inGame;
	my $state = $self->_state(time) or return;
	if ($self->{kore}->walking || ($prefix !~ /^useSelf/ && $state->{engaged} && !$self->_onMyWall)) {
		$args->{return} = 0;
		return;
	}
	my $skill = $self->{kore}->skillHandle($config{$prefix});
	return unless $self->{guard}{$skill} && $state->{engaged};
	$args->{return} = 0 unless $state->{planner}->covers($state, $self->_lockSeconds($skill));
	return;
}

sub _onAI {
	my ($self) = @_;
	my $kore = $self->{kore};
	if (!$kore->inGame) {
		$self->{lock} = undef;
		delete $self->{hold};
		return;
	}
	$self->_holdPosition;
	return if time - $self->{lastTick} < $DECISION_INTERVAL;
	$self->{lastTick} = time;

	my $now = time;
	$self->_trackLock($now);
	$self->{ledger}->sync($kore->myWalls, $now);
	my $state = $self->_state($now);
	$self->_updateHold($state);
	$wallCovers = !$state || ($self->_standingStill && $state->{planner}->covers($state, $self->_lockSeconds('WZ_VERMILION'))) ? 1 : 0;
	return if !$state || $kore->busy;

	my $level = $kore->wallLevel($self->{level});
	$state->{canCast} = $kore->canCast($level);
	my $action = $state->{planner}->decide($state) or return;

	message sprintf("[%s] %s at (%d, %d): %s\n", $self->{name}, $action->{type}, $action->{x}, $action->{y}, $action->{reason}), 'info';
	if ($action->{type} eq 'wall') {
		$kore->castWall($level, $action);
	} else {
		$wallCovers = 0;
		$kore->move($action);
	}
	return;
}

# Once a listed monster within reach is engaged, OpenKore does not walk the
# character anywhere: not up to a target (its bugs included) nor away from
# one. The plugin's own steps go through. Before that OpenKore may walk up to
# pull it. OpenKore sends a route's first step in the cycle it creates the
# route, so the step itself is refused here, and the route is dropped on the
# next cycle.
sub _onRouteStep {
	my ($self, $args) = @_;
	return unless $self->{kore}->isOpenkoreWalk($args->{args}) && $self->_engagedNearby;
	$args->{return} = 1;
	return;
}

# Runs on every AI cycle, before OpenKore's tasks: drops OpenKore's walk (see
# _onRouteStep), and a cast queued while the character is not standing still
# on its wall (an eventMacro command runs a moment after its condition held).
# Safety Wall and Heal stay free.
sub _holdPosition {
	my ($self) = @_;
	my $kore = $self->{kore};
	return unless $self->_engagedNearby;
	if ($kore->openkoreWalkOnTop) {
		$kore->dropTopTask;
		return;
	}
	my $skill = $kore->pendingSkill or return;
	return if $skill eq 'MG_SAFETYWALL' || $skill eq 'AL_HEAL';
	my $state = $self->_state(time) or return;
	return if $self->_standingStill && $state->{planner}->covers($state, $self->_lockSeconds($skill));
	$kore->dropTopTask;
	return;
}

sub _standingStill {
	my ($self) = @_;
	return $self->_onMyWall && !$self->{kore}->walking && !$self->{kore}->walkQueued;
}

sub _engagedNearby {
	my ($self) = @_;
	my $threat = $self->_nearestThreat;
	return 0 unless $threat && $threat->{engaged};
	return 1 if $threat->{distance} <= $self->{planner}{dist};
	my $hold = $self->{hold};
	return $hold && $hold->{id} eq $threat->{id} && $hold->{map} eq $self->{kore}->mapName ? 1 : 0;
}

sub _onMyWall {
	my ($self) = @_;
	my $me = $self->{kore}->me;
	return scalar grep { $_->{x} == $me->{x} && $_->{y} == $me->{y} } @{ $self->{kore}->myWalls };
}

# How long each skill locks the character: from its cast to the end of its
# Water Ball volley, if any. The longest of the last few casts is kept per
# skill; before one is measured a lock counts as $UNKNOWN_LOCK seconds.
sub _trackLock {
	my ($self, $now) = @_;
	my $skill = $self->{kore}->lockingSkill;
	my $lock = $self->{lock};
	return if $lock && $skill && $lock->{skill} eq $skill;
	if ($lock) {
		delete $self->{lock};
		my $seconds = $now - $lock->{start};
		if ($seconds <= $LONGEST_LOCK) {
			my $samples = $self->{locks}{ $lock->{skill} } ||= [];
			push @$samples, $seconds;
			shift @$samples while @$samples > $LOCK_SAMPLES;
		}
	}
	$self->{lock} = { skill => $skill, start => $now } if $skill;
	return;
}

sub _lockSeconds {
	my ($self, $skill) = @_;
	my $samples = $self->{locks}{$skill} or return $UNKNOWN_LOCK;
	my ($longest) = sort { $b <=> $a } @$samples;
	return $longest;
}

sub _attackRate {
	my ($self, $now) = @_;
	my $times = $self->{attackTimes};
	shift @$times while @$times && $now - $times->[0] > $RATE_WINDOW;
	return @$times / $RATE_WINDOW;
}

sub _nearestThreat {
	my ($self) = @_;
	my $hold = $self->{hold};
	my $preferred = $hold && $hold->{map} eq $self->{kore}->mapName ? $hold->{id} : undef;
	return $self->{kore}->nearestMonster($self->{monsters}, $preferred, $self->{planner}{dist});
}

sub _updateHold {
	my ($self, $state) = @_;
	delete $self->{hold} unless $state && $state->{holdStrip};
	return unless $state && $state->{planner}{pattern} eq 'hold';
	unless ($state->{holdStrip}) {
		return if $state->{threat}{distance} > $state->{planner}{dist};
		my $strip = $state->{planner}->holdStrip($state);
		return unless @$strip;
		$self->{hold} = { id => $state->{threat}{id}, map => $state->{map}, cells => $strip,
			starting => $state->{planner}{holdAnchor} ? 1 : 0 };
		$state->{holdStrip} = $strip;
		message sprintf("[%s] hold strip %s\n", $self->{name}, join(' ', map { "($_->{x}, $_->{y})" } @$strip)), 'info';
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
	return;
}

sub _state {
	my ($self, $now, $threat) = @_;
	my $kore = $self->{kore};
	$threat ||= $self->_nearestThreat or return undef;
	my $profile = $self->{monsters}{ $threat->{nameID} };
	my $map = $kore->mapName;
	my $hold = $self->{hold};
	my $strip;
	if ($hold && $hold->{id} eq $threat->{id} && $hold->{map} eq $map) {
		$strip = $hold->{starting} ? [$hold->{cells}[0]] : $hold->{cells};
	}
	my $water = ($self->{waterOnly} || $profile->{planner}{preferWater}) ? $kore->water : undef;
	return {
		planner    => $profile->{planner},
		holdStrip  => $strip,
		me         => $kore->me,
		threat     => $threat,
		engaged    => $threat->{engaged},
		map        => $map,
		walls      => $self->{ledger}->walls($now),
		walkable   => $kore->walkable,
		footing    => $self->{waterOnly} ? $water : undef,
		water      => $water,
		hits       => $profile->{hits},
		attackRate => $self->_attackRate($now),
		castSeconds => $self->_lockSeconds('MG_SAFETYWALL'),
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
