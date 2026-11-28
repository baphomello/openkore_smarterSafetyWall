package SafetyWall::Plugin;

# Composition root: reads safetyWall.txt, keeps the ledger in step with the
# server and runs the planner on each AI cycle while a listed monster is close.

use strict;
use warnings;

use Time::HiRes qw(time);

use FileParsers qw(parseConfigFile);
use Globals qw($accountID);
use Log qw(message error);
use Plugins;

use SafetyWall::Kore;
use SafetyWall::Ledger;
use SafetyWall::Planner;

# Below the server's own skill delays, so pacing never adds lag.
my $DECISION_INTERVAL = 0.15;

sub new {
	my ($class, %args) = @_;
	return bless {
		name         => $args{name},
		settingsFile => $args{settingsFile},
		kore         => SafetyWall::Kore->new,
		ledger       => SafetyWall::Ledger->new,
		planner      => undef,
		monsters     => {},
		hookIds      => undef,
		lastTick     => 0,
	}, $class;
}

sub load {
	my ($self) = @_;
	$self->_loadSettings or return;
	$self->{hookIds} = Plugins::addHooks(
		['AI_pre', sub { $self->_onAI }],
		['packet_attack', sub { $self->_onAttack($_[1]{targetID}, $_[1]{dmg}) }],
		['packet/skill_use', sub { $self->_onAttack($_[1]{targetID}, $_[1]{damage}) }],
		['packet_skillfail', sub { $self->_onSkillFailed($_[1]) }],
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
	for (my $i = 0; exists $settings{"monster_$i"}; $i++) {
		$self->{monsters}{ $settings{"monster_$i"} } = { hits => $settings{"monster_${i}_hits"} };
	}
	$self->{planner} = eval {
		SafetyWall::Planner->new(pattern => $settings{pattern}, dist => $settings{distance}, expiryMargin => $settings{secondsBeforeExpiry});
	};
	if (!$self->{planner}) {
		error sprintf("[%s] %s: %s", $self->{name}, $self->{settingsFile}, $@);
		return 0;
	}
	$self->{level} = $settings{level};
	$self->{waterOnly} = ($settings{footing} || '') eq 'water';
	message sprintf("[%s] %d monster(s), pattern %s%s\n", $self->{name}, scalar keys %{ $self->{monsters} },
		$self->{planner}{pattern}, $self->{waterOnly} ? ', water cells only' : ''), 'info';
	return 1;
}

sub _onAttack {
	my ($self, $targetID, $damage) = @_;
	return unless defined $targetID && $targetID eq $accountID && $self->{kore}->inGame;
	$self->{ledger}->attacked($self->{kore}->me, $damage);
	return;
}

sub _onSkillFailed {
	my ($self, $args) = @_;
	my $cell = $self->{kore}->noteSkillFailed($args->{skillID}, $args->{cause}) or return;
	message sprintf("[%s] (%d, %d) is not water for the server; walls avoid it now\n", $self->{name}, $cell->{x}, $cell->{y}), 'info';
	return;
}

sub _onAI {
	my ($self) = @_;
	return if time - $self->{lastTick} < $DECISION_INTERVAL;
	$self->{lastTick} = time;
	my $kore = $self->{kore};
	return unless $kore->inGame;

	my $now = time;
	$self->{ledger}->sync($kore->myWalls, $now);
	my $threat = $kore->nearestMonster($self->{monsters}) or return;
	return if $kore->busy;

	my $level = $kore->wallLevel($self->{level});
	my $action = $self->{planner}->decide({
		me       => $kore->me,
		threat   => $threat,
		walls    => $self->{ledger}->walls($now),
		walkable => $kore->walkable,
		footing  => $self->{waterOnly} ? $kore->water : undef,
		canCast  => $kore->canCast($level),
		hits     => $self->{monsters}{ $threat->{nameID} }{hits},
	}) or return;

	message sprintf("[%s] %s at (%d, %d): %s\n", $self->{name}, $action->{type}, $action->{x}, $action->{y}, $action->{reason}), 'info';
	if ($action->{type} eq 'wall') {
		$kore->castWall($level, $action);
	} else {
		$kore->move($action);
	}
	return;
}

1;
