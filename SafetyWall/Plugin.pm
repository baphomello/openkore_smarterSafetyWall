package SafetyWall::Plugin;

use strict;
use warnings;

use Time::HiRes qw(time);
use AI ();
use Log qw(message error);
use Network::PacketParser qw(ACTION_ATTACK_LUCKY);
use Plugins;
use Scalar::Util qw(weaken);
use Utils ();

use SafetyWall::Encounter;
use SafetyWall::Gate;
use SafetyWall::Kore;
use SafetyWall::Kore::SkillEvents qw(skillHooks);
use SafetyWall::Settings;

use constant DECISION_INTERVAL => 0.15;
use constant RELEASE_VERSION => '0.1.0-beta';

our $wallCovers = 1;
my $active;

sub covers {
	my ($skill) = @_;
	return 1 unless $active && $active->{kore}->inGame;
	my $now = time;
	my $encounter = $active->{encounter};
	$encounter->sync($now);
	return $active->{gate}->covers($encounter->state($now), $skill || 'WZ_VERMILION');
}

sub new {
	my ($class, %args) = @_;
	return bless { %args, kore => SafetyWall::Kore->new, lastTick => 0 }, $class;
}

sub load {
	my ($self, $settingsFile) = @_;
	if (!Utils->can('actorFinishedMovement')) {
		error "[$self->{name}] Requires OpenKore 1c49aede4 or newer (missing Utils::actorFinishedMovement). Update OpenKore to enable the plugin.\n";
		return;
	}
	$settingsFile ||= $self->{settingsFile};
	my $settings = eval { SafetyWall::Settings->load($settingsFile) };
	if (!$settings) {
		error sprintf("[%s] %s: %s", $self->{name}, $settingsFile, $@);
		return;
	}
	my $reloading = $self->{encounter};
	my $encounter = $self->{encounter} ||= SafetyWall::Encounter->new($self->{kore}, $settings);
	$encounter->useSettings($settings) if $reloading;
	$self->{settingsFile} = $settingsFile;
	my $gate = $self->{gate} ||= SafetyWall::Gate->new($self->{kore}, $encounter);
	$gate->useSettings($settings);
	my $rotation = $gate->rotation;
	$active = $self;
	weaken($active);
	$self->{lastTick} = 0;
	if ($self->{kore}->inGame) {
		my $now = time;
		$encounter->sync($now, inherited => !$reloading);
		$self->_publishCoverage($encounter->state($now));
	}
	message sprintf("[%s] %s: %d monster(s), default pattern %s%s, guarding %s\n",
		$self->{name}, RELEASE_VERSION, scalar keys %{ $settings->{monsters} }, $settings->{planner}->pattern,
		($settings->{waterOnly} ? ', water' : '') . ($settings->{planner}->wallHug ? ', wall hug' : ''),
		join(', ', sort keys %{ $settings->{guard} })), 'info';
	return 1 if $self->{hookIds};
	$self->{hookIds} = Plugins::addHooks(
		['AI_start', sub { $self->_onAI($_[1]) }],
		['mainLoop_post', sub { $encounter->endCycle }],
		['route_before_move', sub {
			my $args = $_[1];
			$args->{return} = 1 if $self->{kore}->inGame
				&& AI::state() == AI::AUTO && $gate->vetoRoute($args->{args}, time);
		}],
		['packet/character_moves', sub {
			$encounter->moveStarted($self->{kore}->moveDestination, time)
				if !$_[1]{return} && $self->{kore}->inGame;
		}],
		['packet/actor_movement_interrupted', sub {
			my $packet = $_[1];
			$encounter->moveInterrupted($packet, time)
				if !$packet->{return} && $self->{kore}->inGame && $self->{kore}->targetsMe($packet->{ID});
		}],
		['packet_attack', sub {
			my $packet = $_[1];
			my $luckyDodge = ($packet->{type} // 0) == ACTION_ATTACK_LUCKY;
			$self->_onAttack(@$packet{qw(sourceID targetID dmg)}, 0, $luckyDodge);
		}],
		skillHooks($self->{kore}, $self->{name}, sub { $self->_onAttack(@_) },
			sub { $encounter->wallRejected(time, @_) }, sub { $encounter->discardLock(@_) }),
		['checkMonsterAutoAttack', sub { $gate->target($_[1], time) }],
		['getBestTarget', sub { $gate->candidates($_[1], time) }],
		['checkSelfCondition', sub { $gate->slot($_[1], time) }],
		['AI::Attack::main', sub { $rotation->attackFinished($_[1]{target}, time) }],
		['AI_post', sub { $rotation->finishCycle(time) }],
		['packet_pre/sendAttack', sub { $rotation->attackSent }],
		['Network::Receive::map_changed', sub { $encounter->mapChanged; $gate->reset }],
	);
	return 1;
}

sub unload {
	my ($self) = @_;
	Plugins::delHooks($self->{hookIds}) if $self->{hookIds};
	$self->{hookIds} = undef;
	undef $active if $active && $active == $self;
	$wallCovers = 1;
	return;
}

sub _onAttack {
	my ($self, $sourceID, $targetID, $damage, $isSkill, $luckyDodge) = @_;
	return unless $self->{kore}->targetsMe($targetID) && $self->{kore}->inGame;
	$self->{encounter}->recordAttack(time, $sourceID, $damage, $isSkill, $luckyDodge);
	return;
}

sub _onAI {
	my ($self, $args) = @_;
	return unless $args->{state} == AI::AUTO;
	return if (AI::action() // '') eq 'clientSuspend';
	my ($kore, $encounter) = @$self{qw(kore encounter)};
	if (!$kore->inGame) {
		$encounter->mapChanged;
		$self->{gate}->reset;
		delete $self->{wasBusy};
		return;
	}
	$self->{gate}->rotation->beginCycle;
	$encounter->beginCycle;
	my $now = time;
	my $due = $now - $self->{lastTick} >= DECISION_INTERVAL;
	$encounter->sync($now) if $due;
	my $route = $kore->openkoreWalkOnTop;
	$kore->dropAttackRoute($route) if $route && $self->{gate}->vetoRoute($route, $now);
	my $skill = $kore->lockingSkill;
	$encounter->sampleLock($skill, $now);
	my $busy = $kore->busy($skill);
	my $released = $self->{wasBusy} && !$busy;
	$self->{wasBusy} = $busy;
	return unless $released || $due;
	$self->{lastTick} = $now;
	$encounter->sync($now) unless $due;
	my ($state, $strip) = $encounter->planningState($now);
	if ($strip) {
		message sprintf("[%s] hold strip %s\n", $self->{name},
			join(' ', map { "($_->{x}, $_->{y})" } @$strip)), 'info';
	}
	$self->_publishCoverage($state);
	if (!$state || $busy) {
		$self->{gate}->rotation->take(undef, $now);
		return;
	}

	my $rotation = $self->{gate}->rotation->take((AI::action() // '') eq 'skill_use' ? undef : $state, $now);
	my $action = $encounter->nextAction($state, $now, 0, $rotation);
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

sub _publishCoverage {
	my ($self, $state) = @_;
	$wallCovers = $self->{gate}->covers($state, 'WZ_VERMILION');
}

1;
