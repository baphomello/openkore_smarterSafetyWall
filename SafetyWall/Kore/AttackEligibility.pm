package SafetyWall::Kore::AttackEligibility;

use strict;
use warnings;

use Exporter 'import';
use Globals qw($char %config);
use Skill ();
use Utils ();
use Utils::DataStructures qw(existsInList);

our @EXPORT_OK = qw(attackSlotEligible);

sub attackSlotEligible {
	my ($self, $prefix, $skill, $target, $args) = @_;
	my ($kind, $index) = $prefix =~ /\A(attackSkillSlot|attackComboSlot)_(\d+)\z/;
	return 0 unless defined $index;
	my $combo = $kind eq 'attackComboSlot';
	if ($combo) {
		my $after = $config{"${prefix}_afterSkill"} or return 0;
		return 0 if $config{"${prefix}_autoCombo"};
		return 0 unless defined $char->{last_skill_used}
			&& Skill->new(auto => $after)->getIDN == $char->{last_skill_used};
		return 0 if $config{"${prefix}_isSelfSkill"} && defined $args->{ID}
			&& ($args->{ID} // '') ne ($char->{last_skill_target} // '');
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
