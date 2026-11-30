package SafetyWall::Plugin;

use strict;
use warnings;

use Time::HiRes qw(time);
use Log qw(message error);
use Plugins;

use SafetyWall::Encounter;
use SafetyWall::Kore;
use SafetyWall::Kore::SkillEvents qw(skillHooks);
use SafetyWall::Settings;

use constant DECISION_INTERVAL => 0.15;

# Public eventMacro condition, based on the wall coverage for Lord of Vermilion.
our $wallCovers = 1;

sub new {
	my ($class, %args) = @_;
	return bless {
		name         => $args{name},
		settingsFile => $args{settingsFile},
		kore         => SafetyWall::Kore->new,
		lastTick     => 0,
	}, $class;
}

sub load {
	my ($self) = @_;
	my $settings = eval { SafetyWall::Settings->load($self->{settingsFile}) };
	if (!$settings) {
		error sprintf("[%s] %s: %s", $self->{name}, $self->{settingsFile}, $@);
		return;
	}
	$self->{settings} = $settings;
	my $encounter = $self->{encounter} = SafetyWall::Encounter->new($self->{kore}, $settings);
	message sprintf("[%s] %d monster(s), default pattern %s%s, guarding %s\n",
		$self->{name}, scalar keys %{ $settings->{monsters} }, $settings->{planner}->pattern,
		($settings->{waterOnly} ? ', water' : '') . ($settings->{planner}->wallHug ? ', wall hug' : ''),
		join(', ', sort keys %{ $settings->{guard} })), 'info';
	$self->{hookIds} = Plugins::addHooks(
		['AI_pre', sub { $self->_onAI }],
		['route_before_move', sub { $self->_onRouteStep($_[1]) }],
		['packet_attack', sub { $self->_onAttack(@{ $_[1] }{qw(sourceID targetID dmg)}) }],
		skillHooks($self->{kore}, $self->{name}, sub { $self->_onAttack(@_) }, sub { $encounter->wallRejected(time) }),
		['checkMonsterAutoAttack', sub { $self->_onAutoAttackCheck($_[1]) }],
		['checkSelfCondition', sub { $self->_onSelfConditionCheck($_[1]) }],
		['Network::Receive::map_changed', sub { $encounter->mapChanged }],
	);
	return;
}

sub unload {
	my ($self) = @_;
	Plugins::delHooks($self->{hookIds}) if $self->{hookIds};
	$self->{hookIds} = undef;
	return;
}

sub _onAttack {
	my ($self, $sourceID, $targetID, $damage, $isSkill) = @_;
	return unless $self->{kore}->targetsMe($targetID) && $self->{kore}->inGame;
	$self->{encounter}->recordAttack(time, $sourceID, $damage, $isSkill);
	return;
}

# Wait to initiate an attack if a wall can still be prepared.
sub _onAutoAttackCheck {
	my ($self, $args) = @_;
	my $kore = $self->{kore};
	my $monster = $args->{monster};
	return unless $self->{settings}{monsters}{ $monster->{nameID} } && $kore->inGame;
	my $threat = $kore->monsterThreat($monster) or return;
	return if $threat->{distance} > $self->{settings}{planner}->distance;
	my $now = time;
	my $state = $self->{encounter}->state($now, $threat) or return;
	return if $state->{planner}->wallsReady($state);
	if ($state->{planner}->pattern eq 'hold' && !$state->{holdStrip} && !$state->{engaged}) {
		$state->{holdStrip} = $state->{planner}->holdStrip($state);
	}
	return unless $self->{encounter}->canProtect($state, $now);
	$args->{return} = 0;
	return;
}

# Casting while stepping can interrupt the move onto the new wall.
sub _onSelfConditionCheck {
	my ($self, $args) = @_;
	my $prefix = $args->{prefix} || '';
	my ($slot) = $prefix =~ /^(attackSkillSlot|attackComboSlot|useSelf_skill)_\d+$/;
	my $kore = $self->{kore};
	return unless $slot && $kore->inGame;
	my $attack = $slot ne 'useSelf_skill';
	my $skill = $kore->configuredSkill($prefix) or return;
	my $guarded = $self->{settings}{guard}{$skill};
	return unless $attack || $guarded;
	my $encounter = $self->{encounter};
	my $now = time;
	my $state = $encounter->state($now);
	return unless $encounter->engagedNearby($state) && $encounter->canProtect($state, $now);
	my $pending = $encounter->pendingAction($state, $now);
	if (($pending && $pending eq 'move') || ($attack && !$self->_onMyWall)) {
		$args->{return} = 0;
		return;
	}
	return unless $guarded;
	$args->{return} = 0 unless $state->{planner}->covers($state, $encounter->lockSeconds($skill));
	return;
}

sub _onAI {
	my ($self) = @_;
	my ($kore, $encounter) = @$self{qw(kore encounter)};
	if (!$kore->inGame) {
		$encounter->reset;
		return;
	}
	$self->_stopAttackRoute;
	return if time - $self->{lastTick} < DECISION_INTERVAL;
	$self->{lastTick} = time;

	my $now = time;
	$encounter->sync($now);
	my $state = $encounter->state($now);
	if (my $strip = $encounter->updateHold($state, $now)) {
		message sprintf("[%s] hold strip %s\n", $self->{name},
			join(' ', map { "($_->{x}, $_->{y})" } @$strip)), 'info';
	}
	$wallCovers = !$state || ($self->_standingStill && $state->{planner}->covers($state, $encounter->lockSeconds('WZ_VERMILION'))) ? 1 : 0;
	return if !$state || $kore->busy;

	my $action = $encounter->nextAction($state, $now);
	unless ($action) {
		message "[$self->{name}] Protection unavailable. Yielding to OpenKore.\n", 'info'
			if $encounter->shouldReportUnavailable($state, $now);
		return;
	}

	$encounter->actionRequested($action, $state, $now);
	message sprintf("[%s] %s at (%d, %d): %s\n", $self->{name}, $action->{type}, $action->{x}, $action->{y}, $action->{reason}), 'info';
	if ($action->{type} eq 'wall') {
		$kore->castWall($action->{level}, $action);
	} else {
		$wallCovers = 0;
		$kore->move($action);
	}
	return;
}

sub _onRouteStep {
	my ($self, $args) = @_;
	return unless $self->{kore}->inGame && $self->{kore}->isOpenkoreWalk($args->{args});
	my $now = time;
	my $state = $self->{encounter}->state($now);
	return unless $self->{encounter}->engagedNearby($state) && $self->{encounter}->canProtect($state, $now);
	$args->{return} = 1;
	return;
}

sub _stopAttackRoute {
	my ($self) = @_;
	my $kore = $self->{kore};
	return unless $kore->openkoreWalkOnTop;
	my $now = time;
	my $state = $self->{encounter}->state($now);
	return unless $self->{encounter}->engagedNearby($state) && $self->{encounter}->canProtect($state, $now);
	$kore->dropTopTask;
	return;
}

sub _standingStill {
	my ($self) = @_;
	return $self->_onMyWall && !$self->{kore}->walking && !$self->{kore}->walkQueued;
}

sub _onMyWall {
	my ($self) = @_;
	my $me = $self->{kore}->me;
	return scalar grep { $_->{x} == $me->{x} && $_->{y} == $me->{y} } @{ $self->{kore}->myWalls };
}

1;
