package MvpTactician::Plugin;

use strict;
use warnings;

use Time::HiRes qw(time);

use Commands;
use Globals qw(%config);
use Log qw(message error);
use Plugins;

use MvpTactician::Adapter::Kore;
use MvpTactician::Tactic::SafetyWalls;

# Zero memorial Ancient Golden Thief Bug: the boss, its eggs and what hatches.
# Servers without the Zero sprites send a stand-in sprite ID, so names (cut to
# 23 characters by the name packet) identify the monsters as well.
my %GTB_ROSTER = (
	boss => { ids => [3975], names => [qr/^Ancient Golden Thief Bu/] },
	eggs => { ids => [3974], names => [qr/^Ancient Thief Bug Egg/] },
	adds => { ids => [3973, 3972], names => [qr/^Sewer (?:Giant )?Thief Bug/] },
);

# Below one AI cycle of the server's own skill delay, so pacing never adds lag.
my $DECISION_INTERVAL = 0.15;

sub new {
	my ($class, %args) = @_;
	return bless {
		name       => $args{name},
		version    => $args{version},
		mode       => 'idle',
		commandIds => undef,
		hookIds    => undef,
		adapter    => MvpTactician::Adapter::Kore->new(
			roster => \%GTB_ROSTER,
			skills => [qw(MG_SAFETYWALL WZ_QUAGMIRE WZ_VERMILION WZ_WATERBALL)],
		),
		tactic     => undef,
		lastTick   => 0,
		lastReason => '',
		fight      => undef,
	}, $class;
}

sub load {
	my ($self) = @_;
	$self->{commandIds} = Commands::register([
		'mvpt',
		[
			'MVP tactician: safe casting tactics for Wizard classes.',
			['start', 'Fight the Golden Thief Bug from Safety Walls (config mvpt_pattern: kite or around).'],
			['observe', 'Log the decisions without acting.'],
			['stop', 'Stop deciding and print the fight summary.'],
			['status', 'Show the mode and the fight summary.'],
		],
		sub { $self->_onCommand(@_) },
	]);
	$self->{hookIds} = Plugins::addHooks(
		['AI_pre', sub { $self->_onAI }],
		['monster_disappeared', sub { $self->_onMonsterGone($_[1]{monster}) }],
		['packet_skillfail', sub { $self->_onSkillFailed($_[1]) }],
	);
	return;
}

sub unload {
	my ($self) = @_;
	Commands::unregister($self->{commandIds}) if $self->{commandIds};
	Plugins::delHooks($self->{hookIds}) if $self->{hookIds};
	$self->{commandIds} = $self->{hookIds} = undef;
	return;
}

sub _onCommand {
	my ($self, undef, $args) = @_;
	my ($subcommand) = split ' ', (defined $args ? $args : '');
	$subcommand = 'status' unless defined $subcommand;

	if ($subcommand eq 'start' || $subcommand eq 'observe') {
		my $pattern = $config{mvpt_pattern} || 'kite';
		$self->{tactic} = eval { MvpTactician::Tactic::SafetyWalls->new(pattern => $pattern) };
		if (!$self->{tactic}) {
			error sprintf("[%s] mvpt_pattern must be one of: %s\n", $self->{name}, join(', ', @MvpTactician::Tactic::SafetyWalls::PATTERNS));
			return;
		}
		$self->{mode} = $subcommand eq 'start' ? 'fight' : 'observe';
		$self->{fight} = _newFight();
		$self->{lastReason} = '';
		message sprintf("[%s] mode: %s, pattern: %s\n", $self->{name}, $self->{mode}, $pattern), 'info';
	} elsif ($subcommand eq 'stop') {
		$self->{mode} = 'idle';
		$self->_report('stopped');
	} elsif ($subcommand eq 'status') {
		message sprintf("[%s] version %s, mode: %s\n", $self->{name}, $self->{version}, $self->{mode}), 'info';
		$self->_report('so far') if $self->{fight};
	} else {
		error sprintf("[%s] Unknown subcommand '%s'. Usage: mvpt start|observe|stop|status\n", $self->{name}, $subcommand);
	}
	return;
}

sub _onAI {
	my ($self) = @_;
	return if $self->{mode} eq 'idle';
	return if time - $self->{lastTick} < $DECISION_INTERVAL;
	$self->{lastTick} = time;
	my $adapter = $self->{adapter};
	return unless $adapter->inGame;

	my $state = $adapter->snapshot;
	$self->_track($state);
	if ($state->{me}{dead}) {
		$self->{mode} = 'idle';
		$self->_report('died');
		return;
	}
	return unless $state->{boss};
	return if $self->{mode} eq 'fight' && $adapter->busy;

	my $action = $self->{tactic}->decide($state) or return;
	if ($self->{mode} eq 'observe') {
		message sprintf("[%s] would %s\n", $self->{name}, _describe($action)), 'info' if $action->{reason} ne $self->{lastReason};
		$self->{lastReason} = $action->{reason};
		return;
	}
	$self->{fight}{actions}{ $action->{skill} || 'move' }++;
	message sprintf("[%s] %s\n", $self->{name}, _describe($action)), 'info';
	$adapter->execute($action);
	return;
}

# A boss that only walks out of sight pauses the fight; only its death ends it.
sub _onMonsterGone {
	my ($self, $monster) = @_;
	return if $self->{mode} eq 'idle' || !$monster->{dead} || !$self->{adapter}->isBoss($monster);
	$self->{mode} = 'idle';
	$self->_report('boss killed');
	return;
}

sub _onSkillFailed {
	my ($self, $args) = @_;
	my $cell = $self->{adapter}->noteSkillFailed($args->{skillID}, $args->{cause}) or return;
	message sprintf("[%s] (%d, %d) is not water for the server; no more Water Ball from it\n", $self->{name}, $cell->{x}, $cell->{y}), 'info';
	return;
}

sub _newFight {
	return { started => time, eggs => {}, adds => {}, actions => {}, lowestHp => undef };
}

sub _track {
	my ($self, $state) = @_;
	my $fight = $self->{fight};
	$fight->{eggs}{ $_->{id} } = 1 for @{ $state->{eggs} };
	$fight->{adds}{ $_->{id} } = 1 for @{ $state->{adds} };
	$fight->{lowestHp} = $state->{me}{hp} if !defined $fight->{lowestHp} || $state->{me}{hp} < $fight->{lowestHp};
	return;
}

sub _report {
	my ($self, $why) = @_;
	my $fight = $self->{fight} or return;
	my $actions = join(', ', map { "$_=$fight->{actions}{$_}" } sort keys %{ $fight->{actions} }) || 'none';
	message sprintf("[%s] %s after %.1fs: eggs seen %d, hatched adds %d, lowest HP %s, actions %s\n",
		$self->{name}, $why, time - $fight->{started}, scalar keys %{ $fight->{eggs} },
		scalar keys %{ $fight->{adds} }, defined $fight->{lowestHp} ? $fight->{lowestHp} : '?', $actions), 'info';
	return;
}

sub _describe {
	my ($action) = @_;
	my $where = $action->{type} eq 'skill_target' ? 'on the boss' : "at ($action->{x}, $action->{y})";
	return sprintf('%s %s: %s', $action->{skill} || 'move', $where, $action->{reason});
}

1;
