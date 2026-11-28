package SafetyWall::Kore;

# The only package that reads OpenKore globals or queues anything: the
# planner gets plain cells from it, and its answers go back to OpenKore's AI
# queue as ordinary tasks, above whatever OpenKore was doing.

use strict;
use warnings;

use Time::HiRes qw(time);

use AI ();
use Globals qw($char $accountID $field $monstersList %spells);
use Skill;
use Utils ();

use constant {
	BLUE_GEMSTONE    => 717,
	SAFETY_WALL_UNIT => 0x7E,
	WATER_BALL_UNIT  => 0x86,
};

sub new {
	my ($class) = @_;
	return bless { dry => {} }, $class;
}

sub inGame {
	return $char && $field && $monstersList && !$char->{dead} ? 1 : 0;
}

# Only the server's own lock makes the plugin wait, not OpenKore's queue:
# OpenKore's attack requests its next skill as soon as the last one ends, even
# while the server still refuses it, so waiting for its requests would leave
# no room for a wall. A wall queued on top goes first.
# The server ignores a skill request during a cast, until the caster's attack
# motion has passed since the last cast, and while Water Ball balls are still
# firing (each ball renews that lock; OpenKore counts every ball as a finished
# cast). A move task ends as soon as the server accepts the move, so the walk
# itself is checked too; otherwise the same move would be sent every tick.
sub busy {
	return 1 if $char->{casting};
	for my $i (0 .. $#Globals::ai_seq) {
		return 1 if $Globals::ai_seq[$i] eq 'skill_use' && ($Globals::ai_seq_args[$i]{skillHandle} || '') eq 'MG_SAFETYWALL';
	}
	return 1 if grep { AI::action() eq $_ } qw(move route);
	return 1 unless Utils::actorFinishedMovement($char);
	return 1 if _mySpells(WATER_BALL_UNIT);
	my $motion = ($char->{attack_delay} || 0) / 1000;
	return 1 if $char->{last_skill_time} && time - $char->{last_skill_time} < $motion;
	return 0;
}

sub me {
	return { %{ $char->position } };
}

sub myWalls {
	return [ map { { id => $_->{ID}, %{ $_->{pos} }, level => $_->{lvl} || 1 } } _mySpells(SAFETY_WALL_UNIT) ];
}

# The nearest monster whose ID is listed, with that ID.
sub nearestMonster {
	my ($self, $ids) = @_;
	my $me = $char->position;
	my $best;
	for my $monster (@{ $monstersList->getItems }) {
		next if $monster->{dead} || !$ids->{ $monster->{nameID} };
		my $position = $monster->position or next;
		my $distance = Utils::blockDistance($me, $position);
		$best = { %$position, nameID => $monster->{nameID}, distance => $distance } if !$best || $distance < $best->{distance};
	}
	return $best;
}

sub walkable {
	return sub { $field->isWalkable(@_) };
}

sub water {
	my ($self) = @_;
	my $dry = $self->{dry}{ $field->baseName } || {};
	return sub { $field->isWater(@_) && !$dry->{"$_[0],$_[1]"} };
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

# The configured level, capped at the learned one.
sub wallLevel {
	my ($self, $wanted) = @_;
	my $level = $char->getSkillLevelByHandle('MG_SAFETYWALL') || 0;
	return $wanted && $wanted < $level ? $wanted : $level;
}

sub canCast {
	my ($self, $level) = @_;
	return 0 unless $level;
	return 0 if $char->statusActive('EFST_POSTDELAY') || $char->statusActive('MG_SAFETYWALL_DELAY');
	return 0 if $char->{sp} < (Skill->new(handle => 'MG_SAFETYWALL')->getSP($level) || 0);
	my $gem = $char->inventory->getByNameID(BLUE_GEMSTONE);
	return $gem && $gem->{amount} ? 1 : 0;
}

sub castWall {
	my ($self, $level, $cell) = @_;
	AI::ai_skillUse('MG_SAFETYWALL', $level, 0, 0, $cell->{x}, $cell->{y});
	return;
}

sub move {
	my ($self, $cell) = @_;
	$char->move($cell->{x}, $cell->{y});
	return;
}

sub _mySpells {
	my ($type) = @_;
	return grep { $_->{type} == $type && $_->{sourceID} eq $accountID } values %spells;
}

1;
