package SafetyWall::Kore;

use strict;
use warnings;

use Time::HiRes qw(time);

use Globals qw($char $accountID $field $monstersList %config);
use Skill;
use Utils ();

use SafetyWall::Kore::CastLock;
use SafetyWall::Kore::Actions qw(busy walkQueued castWall move);
use SafetyWall::Kore::AttackEligibility qw(attackSlotEligible deferNoMethodTimeout);
use SafetyWall::Kore::Ground;
use SafetyWall::Kore::Water;
use SafetyWall::Kore::Routes qw(openkoreWalkOnTop isOpenkoreWalk dropAttackRoute attackApproach isPlayer canStep);
use SafetyWall::Kore::Threats qw(monsterThreat nearestMonster monsterNameID);

use constant {
	BLUE_GEMSTONE    => 717,
	WATER_BALL_SKILL => SafetyWall::Kore::Water::SKILL_ID,
	WATER_BALL_HIT_WINDOW => 0.25,
};

sub new {
	my ($class) = @_;
	return bless { castLock => SafetyWall::Kore::CastLock->new, ground => SafetyWall::Kore::Ground->new,
		water => SafetyWall::Kore::Water->new }, $class;
}

sub castLock { return $_[0]{castLock} }
sub ground { return $_[0]{ground} }
sub water { return $_[0]{water} }

sub inGame {
	return $char && $field && $monstersList && !$char->{dead} ? 1 : 0;
}

sub monsterPosition {
	my ($self, $id) = @_;
	my $monster = $monstersList->getByID($id) or return;
	return if $monster->{dead};
	return $monster->position;
}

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

sub slotMinCastTime {
	my ($self, $prefix) = @_;
	my $value = $config{"${prefix}_minCastTime"};
	return defined $value && $value =~ /\A(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)\z/ ? 0 + $value : 0;
}

sub isWallSkill {
	my ($self, $id) = @_;
	return defined $id && $id == Skill->new(handle => 'MG_SAFETYWALL')->getIDN;
}

sub me {
	return { %{ $char->position } };
}

sub moveDestination {
	return $char && $char->{pos_to} ? { %{ $char->{pos_to} } } : undef;
}

sub walking {
	return Utils::actorFinishedMovement($char) ? 0 : 1;
}

sub walkSpeed { return $char->{walk_speed} }

sub skillOnCooldown {
	my ($self, $handle) = @_;
	return Misc->can('skillOnCooldown') ? Misc::skillOnCooldown(Skill->new(handle => $handle)) : 0;
}

sub timedCombo {
	my ($self, $prefix) = @_;
	return $prefix =~ /\AattackComboSlot_\d+\z/ && $config{"${prefix}_autoCombo"} ? 1 : 0;
}

sub wallPoolBase {
	return 65 * ($char->{int} + ($char->{int_bonus} || 0) + $char->{lv}) + $char->{sp_max};
}

sub mapName {
	return $field ? $field->baseName : undef;
}

sub walkable {
	return sub { $field->isWalkable(@_) };
}

sub wallLevel {
	my ($self, $wanted) = @_;
	my $level = $char->getSkillLevelByHandle('MG_SAFETYWALL') || 0;
	return $wanted && $wanted < $level ? $wanted : $level;
}

sub movementPrevented {
	my $statuses = $char->{statuses} || {};
	return scalar grep { exists $statuses->{$_} } qw(
		BODYSTATE_STUN EFST_BODYSTATE_STUN
		BODYSTATE_FREEZING EFST_BODYSTATE_FREEZING
		BODYSTATE_SLEEP EFST_BODYSTATE_SLEEP
		BODYSTATE_STONECURSE EFST_BODYSTATE_STONECURSE
	);
}

sub castPrevented {
	my ($self) = @_;
	my $statuses = $char->{statuses} || {};
	return $self->movementPrevented || exists $statuses->{HEALTHSTATE_SILENCE}
		|| exists $statuses->{EFST_HEALTHSTATE_SILENCE};
}

sub canCast {
	my ($self, $level, $afterLock, $withoutGemstone) = @_;
	return 0 unless $level;
	return 0 if $char->{muted};
	return 0 if $self->castPrevented;
	return 0 if $char->statusActive('MG_SAFETYWALL_DELAY');
	return 0 if !$afterLock && $self->postDelay;
	return 0 if $char->{sp} < (Skill->new(handle => 'MG_SAFETYWALL')->getSP($level) || 0);
	return 1 if $withoutGemstone || $char->statusActive('EFST_INTOABYSS');
	my $gem = $char->inventory->getByNameID(BLUE_GEMSTONE);
	return $gem && $gem->{amount} ? 1 : 0;
}

1;
