package SafetyWall::Kore::AttackEligibility;

use strict;
use warnings;

use AI ();
use Exporter 'import';
use Globals qw($char $monstersList %config);
use Skill ();
use Time::HiRes qw(time);
use Utils ();
use Utils::DataStructures qw(existsInList);

our @EXPORT_OK = qw(attackSlotEligible deferNoMethodTimeout);

sub deferNoMethodTimeout {
	my ($self, $prefix, $skill) = @_;
	return unless (AI::action() // '') eq 'attack';
	my $args = AI::args() || return;
	return unless defined(($args->{ai_attack_failed_give_up} || {})->{time});
	my $target = $monstersList->getByID($args->{ID}) or return;
	return unless $self->attackSlotEligible($prefix, $skill, $target, $args, 1);
	delete $args->{ai_attack_failed_give_up}{time};
	return;
}

sub attackSlotEligible {
	my ($self, $prefix, $skill, $target, $args, $allowTimedCombo) = @_;
	my ($kind, $index) = $prefix =~ /\A(attackSkillSlot|attackComboSlot)_(\d+)\z/;
	return 0 unless defined $index;
	my $combo = $kind eq 'attackComboSlot';
	if ($combo) {
		my $after = $config{"${prefix}_afterSkill"} or return 0;
		my $comboState = $char->{combo_state};
		$comboState = undef if $comboState && (!defined $comboState->{expires_at} || time >= $comboState->{expires_at});
		my $afterID = Skill->new(auto => $after)->getIDN;
		return 0 unless (defined $char->{last_skill_used} && $afterID == $char->{last_skill_used})
			|| ($comboState && defined $comboState->{source_skill} && $afterID == $comboState->{source_skill});
		if ($config{"${prefix}_autoCombo"}) {
			return 0 unless $allowTimedCombo && (($comboState && defined $comboState->{delay}) || $char->{combo_packet});
		}
		my $expected = $comboState && defined $comboState->{target_id} ? $comboState->{target_id} : $char->{last_skill_target};
		return 0 if $config{"${prefix}_isSelfSkill"} && defined $args->{ID}
			&& ($args->{ID} // '') ne ($expected // '');
	}
	my $uses = $combo ? (($args->{attackComboSlot_uses} || {})->{$index} || 0)
		: (($target->{skillUses} || {})->{$skill} || 0);
	my $attempts = ($args->{attackSkillSlot_attempts} || {})->{$index} || 0;
	return 0 if $config{"${prefix}_maxUses"} && $uses >= $config{"${prefix}_maxUses"};
	return 0 if !$combo && $config{"${prefix}_maxAttempts"} && $attempts >= $config{"${prefix}_maxAttempts"};
	my $matches = sub {
		my ($list) = @_;
		return existsInList($list, $target->{name} // '') || existsInList($list, $target->{nameID} // '');
	};
	return 0 if $config{"${prefix}_monsters"} && !$matches->($config{"${prefix}_monsters"});
	return 0 if $config{"${prefix}_notMonsters"} && $matches->($config{"${prefix}_notMonsters"});
	return 0 if !$combo && $config{"${prefix}_previousDamage"}
		&& !Utils::inRange($target->{dmgTo}, $config{"${prefix}_previousDamage"});
	return 0 unless Misc->can('checkMonsterCondition');
	return Misc::checkMonsterCondition("${prefix}_target", $target) ? 1 : 0;
}

1;
