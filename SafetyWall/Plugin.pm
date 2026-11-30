package SafetyWall::Plugin;

use strict;
use warnings;

use Time::HiRes qw(time);
use Log qw(message error);
use Plugins;

use SafetyWall::Encounter;
use SafetyWall::Kore;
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
		['packet/skill_use', sub {
			my $packet = $_[1];
			$self->{kore}->noteSkillDamage($packet);
			$self->_onAttack(@$packet{qw(sourceID targetID damage)}, 1);
		}],
		['packet_skillfail', sub { $self->_onSkillFailed($_[1]) }],
		['checkMonsterAutoAttack', sub { $self->_onAutoAttackCheck($_[1]) }],
		['checkSelfCondition', sub { $self->_onSelfConditionCheck($_[1]) }],
		['Network::Receive::map_changed', sub { $encounter->clearHold }],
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

sub _onSkillFailed {
	my ($self, $args) = @_;
	my $cell = $self->{kore}->noteSkillFailed($args->{skillID}, $args->{cause}) or return;
	message sprintf("[%s] (%d, %d) is not water for the server; walls avoid it now\n", $self->{name}, $cell->{x}, $cell->{y}), 'info';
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
	my $state = $self->{encounter}->state(time, $threat) or return;
	return if $state->{planner}->wallsReady($state);
	return unless $kore->canCast($kore->wallLevel($self->{settings}{level}));
	$args->{return} = 0;
	return;
}

# Casting while stepping can interrupt the move onto the new wall.
sub _onSelfConditionCheck {
	my ($self, $args) = @_;
	my $prefix = $args->{prefix} || '';
	return unless $prefix =~ /^(?:attackSkillSlot|attackComboSlot|useSelf_skill)_\d+$/ && $self->{kore}->inGame;
	my $state = $self->{encounter}->state(time) or return;
	if ($self->{kore}->walking || ($prefix !~ /^useSelf/ && $state->{engaged} && !$self->_onMyWall)) {
		$args->{return} = 0;
		return;
	}
	my $skill = $self->{kore}->configuredSkill($prefix);
	return unless $self->{settings}{guard}{$skill} && $state->{engaged};
	$args->{return} = 0 unless $state->{planner}->covers($state, $self->{encounter}->lockSeconds($skill));
	return;
}

sub _onAI {
	my ($self) = @_;
	my ($kore, $encounter) = @$self{qw(kore encounter)};
	if (!$kore->inGame) {
		$encounter->reset;
		return;
	}
	$self->_holdPosition;
	return if time - $self->{lastTick} < DECISION_INTERVAL;
	$self->{lastTick} = time;

	my $now = time;
	$encounter->sync($now);
	my $state = $encounter->state($now);
	if (my $strip = $encounter->updateHold($state)) {
		message sprintf("[%s] hold strip %s\n", $self->{name},
			join(' ', map { "($_->{x}, $_->{y})" } @$strip)), 'info';
	}
	$wallCovers = !$state || ($self->_standingStill && $state->{planner}->covers($state, $encounter->lockSeconds('WZ_VERMILION'))) ? 1 : 0;
	return if !$state || $kore->busy;

	my $level = $kore->wallLevel($self->{settings}{level});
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

sub _onRouteStep {
	my ($self, $args) = @_;
	return unless $self->{kore}->isOpenkoreWalk($args->{args}) && $self->{encounter}->engagedNearby;
	$args->{return} = 1;
	return;
}

sub _holdPosition {
	my ($self) = @_;
	my $kore = $self->{kore};
	return unless $self->{encounter}->engagedNearby;
	if ($kore->openkoreWalkOnTop) {
		$kore->dropTopTask;
		return;
	}
	my $skill = $kore->pendingSkill or return;
	return if $skill eq 'MG_SAFETYWALL' || $skill eq 'AL_HEAL';
	my $state = $self->{encounter}->state(time) or return;
	return if $self->_standingStill && $state->{planner}->covers($state, $self->{encounter}->lockSeconds($skill));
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
