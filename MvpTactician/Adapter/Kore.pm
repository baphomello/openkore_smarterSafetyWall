package MvpTactician::Adapter::Kore;

# The only package that reads OpenKore globals or sends anything: it turns the
# live game into the plain state hash the tactics read, and turns their
# actions back into AI tasks.

use strict;
use warnings;

use Time::HiRes qw(time);

use AI;
use Globals qw($char $accountID $field $monstersList %spells);
use Skill;
use Utils ();

use constant {
	BLUE_GEMSTONE    => 717,
	SAFETY_WALL_UNIT => 0x7E,
	QUAGMIRE_UNIT    => 0x8E,
	WATER_BALL_UNIT  => 0x86,
};

sub new {
	my ($class, %args) = @_;
	return bless {
		roster => $args{roster},
		skills => $args{skills},
		seenAt => {},
		dry    => {},
	}, $class;
}

# OpenKore's field files and the server's map cache disagree on some water
# cells, and only the server decides. Water Ball fails with cause 0 when the
# caster is not on water, so that cell is remembered as dry for this map.
# Returns the cell when it was newly marked.
sub noteSkillFailed {
	my ($self, $skillID, $cause) = @_;
	return undef unless $char && $field && $cause == 0 && $skillID == Skill->new(handle => 'WZ_WATERBALL')->getIDN;
	my $cell = $char->position or return undef;
	my $dry = $self->{dry}{ $field->baseName } ||= {};
	return undef if $dry->{"$cell->{x},$cell->{y}"}++;
	return $cell;
}

sub inGame {
	return $char && $field && $monstersList ? 1 : 0;
}

# The server ignores a skill request until the caster's attack motion has
# passed since the last cast, and while Water Ball balls are still firing
# (each ball renews that lock). OpenKore counts every ball as a successful
# cast, so a request sent then is dropped as done and only costs time.
#
# A move task ends as soon as the server accepts the move, so the walk itself
# is checked separately; otherwise the same move would be sent every tick.
sub busy {
	return 1 if $char->{casting};
	return 1 if AI::inQueue('skill_use');
	return 1 if grep { AI::action() eq $_ } qw(move route);
	return 1 unless Utils::actorFinishedMovement($char);
	return 1 if _mySpells(WATER_BALL_UNIT);
	my $motion = ($char->{attack_delay} || 0) / 1000;
	return 1 if $char->{last_skill_time} && time - $char->{last_skill_time} < $motion;
	return 0;
}

sub snapshot {
	my ($self) = @_;
	my $roster = $self->{roster};
	my $dry = $self->{dry}{ $field->baseName } || {};
	my %state = (
		me       => { %{ $char->position }, hp => $char->{hp}, sp => $char->{sp}, dead => $char->{dead} ? 1 : 0 },
		myWalls  => $self->_aged(_mySpells(SAFETY_WALL_UNIT)),
		mySwamps => [ map { { %{ $_->{pos} } } } _mySpells(QUAGMIRE_UNIT) ],
		gems     => $self->_gems,
		postDelay => $char->statusActive('EFST_POSTDELAY') ? 1 : 0,
		walkable => sub { $field->isWalkable(@_) },
		water    => sub { $field->isWater(@_) && !$dry->{"$_[0],$_[1]"} },
		eggs     => [],
		adds     => [],
	);
	for my $monster (@{ $monstersList->getItems }) {
		next if $monster->{dead};
		my $position = $monster->position or next;
		my $view = { id => $monster->{ID}, nameID => $monster->{nameID}, %$position };
		if (_isA($monster, $roster->{boss})) {
			$state{boss} = $view;
		} elsif (_isA($monster, $roster->{eggs})) {
			push @{ $state{eggs} }, $view;
		} elsif (_isA($monster, $roster->{adds})) {
			push @{ $state{adds} }, $view;
		}
	}
	for my $handle (@{ $self->{skills} }) {
		my $level = $char->getSkillLevelByHandle($handle) || 0;
		$state{skills}{$handle} = {
			level       => $level,
			sp          => $level ? Skill->new(handle => $handle)->getSP($level) : undef,
			coolingDown => $char->statusActive($handle . '_DELAY') ? 1 : 0,
		};
	}
	return \%state;
}

sub isBoss {
	my ($self, $monster) = @_;
	return _isA($monster, $self->{roster}{boss});
}

sub execute {
	my ($self, $action) = @_;
	if ($action->{type} eq 'move') {
		$char->move($action->{x}, $action->{y});
	} elsif ($action->{type} eq 'skill_ground') {
		AI::ai_skillUse($action->{skill}, $char->getSkillLevelByHandle($action->{skill}), 0, 0, $action->{x}, $action->{y});
	} elsif ($action->{type} eq 'skill_target') {
		AI::ai_skillUse($action->{skill}, $char->getSkillLevelByHandle($action->{skill}), 0, 0, $action->{target});
	}
	return;
}

# The server does not say how long a ground unit has left, so its age counts
# from the moment this adapter first saw it.
sub _aged {
	my ($self, @spells) = @_;
	my $seenAt = $self->{seenAt};
	delete @$seenAt{ grep { !$spells{$_} } keys %$seenAt };
	return [ map { { %{ $_->{pos} }, age => time - ($seenAt->{ $_->{ID} } ||= time) } } @spells ];
}

sub _mySpells {
	my ($type) = @_;
	return grep { $_->{type} == $type && $_->{sourceID} eq $accountID } values %spells;
}

sub _isA {
	my ($monster, $kind) = @_;
	return 1 if grep { $_ == $monster->{nameID} } @{ $kind->{ids} };
	return 1 if defined $monster->{name} && grep { $monster->{name} =~ $_ } @{ $kind->{names} };
	return 0;
}

sub _gems {
	my $gem = $char->inventory->getByNameID(BLUE_GEMSTONE);
	return $gem ? $gem->{amount} : 0;
}

1;
