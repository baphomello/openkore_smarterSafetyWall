package SafetyWall::Kore;

use strict;
use warnings;

use Time::HiRes qw(time);

use AI ();
use Globals qw($char $accountID $field $monstersList %config %spells);
use Skill;
use Utils ();

use SafetyWall::Kore::CastLock;
use SafetyWall::Kore::Ground;
use SafetyWall::Kore::Threats qw(monsterThreat nearestMonster monsterNameID);

use constant {
	BLUE_GEMSTONE    => 717,
	SAFETY_WALL_UNIT => 0x7E,
	WATER_BALL_SKILL => 86,
	WATER_BALL_HIT_WINDOW => 0.25,
};

sub new {
	my ($class) = @_;
	return bless { castLock => SafetyWall::Kore::CastLock->new, ground => SafetyWall::Kore::Ground->new }, $class;
}

sub castLock { return $_[0]{castLock} }
sub ground { return $_[0]{ground} }

sub inGame {
	return $char && $field && $monstersList && !$char->{dead} ? 1 : 0;
}

# Waiting for all of OpenKore's queued attacks can leave no room for a wall.
# The server's movement and cast state can outlast their queued tasks.
sub busy {
	my ($self, $lockingSkill) = @_;
	return 1 if (@_ > 1 ? $lockingSkill : $self->lockingSkill) || $self->postDelay;
	my $action = AI::action() // '';
	return 1 if $action eq 'skill_use' && (AI::args() || {})->{skill_used};
	for my $i (0 .. $#Globals::ai_seq) {
		return 1 if $Globals::ai_seq[$i] eq 'skill_use' && ($Globals::ai_seq_args[$i]{skillHandle} || '') eq 'MG_SAFETYWALL';
	}
	return 1 if $action eq 'move' || $action eq 'route';
	return 1 unless Utils::actorFinishedMovement($char);
	return 0;
}

# OpenKore's own walk on the AI queue's top: an attack approach (to another
# target too) or a run from the target, either of which takes the character
# off its wall.
sub openkoreWalkOnTop {
	return 0 unless (AI::action() // '') eq 'route';
	return isOpenkoreWalk(undef, AI::args());
}

sub isOpenkoreWalk {
	my ($self, $task) = @_;
	return $task && ($task->{attackID} || $task->{runFromTarget}) ? 1 : 0;
}

sub dropTopTask {
	AI::dequeue();
	return;
}

# A walk anywhere in the AI queue, about to start or under way.
sub walkQueued {
	return scalar grep { $_ eq 'move' || $_ eq 'route' } @Globals::ai_seq;
}

# The skill locking the character now: the one being cast, or Water Ball
# while its balls still fire.
sub lockingSkill {
	my ($self) = @_;
	my $skill = $self->castLock->activeSkill(time, $char->{casting});
	return $skill if $skill;
	return time < ($self->{waterBallUntil} || 0) ? 'WZ_WATERBALL' : undef;
}

sub noteVolleyCast {
	my ($self, $packet, $wait) = @_;
	return unless ($packet->{sourceID} || '') eq $accountID && ($packet->{skillID} || 0) == WATER_BALL_SKILL;
	$self->{waterBallUntil} = time + $wait + WATER_BALL_HIT_WINDOW;
	return;
}

sub resetVolley { delete $_[0]{waterBallUntil}; return }

sub postDelay { return $char->statusActive('EFST_POSTDELAY') }

sub noteSkillDamage {
	my ($self, $packet) = @_;
	return unless ($packet->{skillID} || 0) == WATER_BALL_SKILL && ($packet->{sourceID} || '') eq $accountID;
	my $motion = ($packet->{src_speed} || 0) / 1000;
	$self->{waterBallUntil} = time + ($motion > WATER_BALL_HIT_WINDOW ? $motion : WATER_BALL_HIT_WINDOW);
	return;
}

sub targetsMe {
	my ($self, $id) = @_;
	return defined $id && $id eq $accountID;
}

sub configuredSkill {
	my ($self, $prefix) = @_;
	my $identifier = $config{$prefix} or return '';
	my $skill = Skill->new(auto => $identifier);
	return $skill ? $skill->getHandle : '';
}

sub isWallSkill {
	my ($self, $id) = @_;
	return defined $id && $id == Skill->new(handle => 'MG_SAFETYWALL')->getIDN;
}

sub me {
	return { %{ $char->position } };
}

sub myWalls {
	return [ map { { id => $_->{ID}, %{ $_->{pos} }, level => $_->{lvl} } } _mySpells(SAFETY_WALL_UNIT) ];
}

sub walking {
	return Utils::actorFinishedMovement($char) ? 0 : 1;
}

# The Renewal damage pool of my Safety Wall, without its 300 per level
# (rAthena skill_unitsetting: 300 * lv + 65 * (INT + base level) + max SP).
sub wallPoolBase {
	return 65 * ($char->{int} + ($char->{int_bonus} || 0) + $char->{lv}) + $char->{sp_max};
}

sub mapName {
	return $field ? $field->baseName : undef;
}

sub walkable {
	return sub { $field->isWalkable(@_) };
}

sub water {
	my ($self) = @_;
	my $map = $field->baseName;
	return sub { $field->isWater(@_) && !$self->ground->dryAt($map, @_) };
}

sub knownDry { return $_[0]->ground->dryAt($field->baseName, @{ $_[1] }{qw(x y)}) }

# OpenKore's field files and the server's map cache disagree on some water
# cells, and only the server decides. Water Ball fails with cause 0 when the
# caster is not on water, so that cell is remembered as dry for this map.
# Returns the cell when it was newly marked.
sub noteSkillFailed {
	my ($self, $skillID, $cause) = @_;
	return undef unless $char && $field && defined $cause && $cause == 0
		&& defined $skillID && $skillID == Skill->new(handle => 'WZ_WATERBALL')->getIDN;
	my $cell = $char->position or return undef;
	return $self->ground->markDry($field, $cell);
}

# The configured level, capped at the learned one.
sub wallLevel {
	my ($self, $wanted) = @_;
	my $level = $char->getSkillLevelByHandle('MG_SAFETYWALL') || 0;
	return $wanted && $wanted < $level ? $wanted : $level;
}

sub canCast {
	my ($self, $level, $afterLock, $withoutGemstone) = @_;
	return 0 unless $level;
	return 0 if $char->statusActive('EFST_HEALTHSTATE_SILENCE') || $char->statusActive('HEALTHSTATE_SILENCE');
	return 0 if $char->statusActive('MG_SAFETYWALL_DELAY');
	return 0 if !$afterLock && $self->postDelay;
	return 0 if $char->{sp} < (Skill->new(handle => 'MG_SAFETYWALL')->getSP($level) || 0);
	return 1 if $withoutGemstone || $char->statusActive('EFST_INTOABYSS');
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
