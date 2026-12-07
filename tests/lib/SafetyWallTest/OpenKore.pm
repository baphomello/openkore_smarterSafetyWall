package SafetyWallTest::OpenKore;

use strict;
use warnings;
use Exporter 'import';
use SafetyWallTest::Planner qw(hug_walkable);

our @EXPORT_OK = qw(startEncounter hook messages);
our (%settings, %hooks, %pluginCallbacks, @messages, $controlFile);

{
	package Globals;
	use Exporter 'import';
	our @EXPORT_OK = qw($char $accountID $field $monstersList %config %spells);
	our ($char, $accountID, $field, $monstersList, %config, %spells, @ai_seq, @ai_seq_args);
	$INC{'Globals.pm'} = __FILE__;

	package Plugins;
	our $current_plugin_folder;
	sub register {
		my ($name, undef, $unload, $reload) = @_;
		%SafetyWallTest::OpenKore::pluginCallbacks = (unload => $unload, reload => $reload || $unload);
	}
	sub addHooks {
		for my $hook (@_) { $SafetyWallTest::OpenKore::hooks{$hook->[0]} = $hook->[1] }
		return [map { $_->[0] } @_];
	}
	sub delHooks { delete @SafetyWallTest::OpenKore::hooks{@{ $_[0] }} }
	$INC{'Plugins.pm'} = __FILE__;

	package Settings;
	sub getControlFilename { $SafetyWallTest::OpenKore::controlFile }
	sub getControlFolders { ('control') }
	$INC{'Settings.pm'} = __FILE__;

	package Network::PacketParser;
	use Exporter 'import';
	our @EXPORT_OK = qw(ACTION_ATTACK_LUCKY);
	use constant ACTION_ATTACK_LUCKY => 11;
	$INC{'Network/PacketParser.pm'} = __FILE__;

	package AI;
	use constant AUTO => 2;
	sub state { AUTO }
	sub action { $Globals::ai_seq[0] || '' }
	sub args { $Globals::ai_seq_args[0] }
	sub dequeue { shift @Globals::ai_seq; shift @Globals::ai_seq_args }
	sub ai_skillUse {
		my ($handle, $level, undef, undef, $x, $y) = @_;
		unshift @Globals::ai_seq, 'skill_use';
		unshift @Globals::ai_seq_args, { skillHandle => $handle, level => $level, x => $x, y => $y };
	}
	$INC{'AI.pm'} = __FILE__;

	package FileParsers;
	use Exporter 'import';
	our @EXPORT_OK = qw(parseConfigFile);
	sub parseConfigFile { %{ $_[1] } = %SafetyWallTest::OpenKore::settings }
	$INC{'FileParsers.pm'} = __FILE__;

	package Utils;
	sub actorFinishedMovement { !$_[0]{walking} }
	sub blockDistance {
		my ($a, $b) = @_;
		my ($x, $y) = (abs($a->{x} - $b->{x}), abs($a->{y} - $b->{y}));
		return $x > $y ? $x : $y;
	}
	$INC{'Utils.pm'} = __FILE__;

	package Utils::DataStructures;
	use Exporter 'import';
	our @EXPORT_OK = qw(existsInList);
	sub existsInList {
		my ($list, $value) = @_;
		return scalar grep { lc($_) eq lc($value) } split /\s*,\s*/, $list;
	}
	$INC{'Utils/DataStructures.pm'} = __FILE__;

	package Misc;
	sub checkMonsterCondition { 1 }

	package Skill;
	my %skillIDs = (MG_SAFETYWALL => 12, MG_COLDBOLT => 14, MG_FIREBOLT => 19,
		MG_LIGHTNINGBOLT => 20, WZ_WATERBALL => 86, WZ_STORMGUST => 89, WZ_QUAGMIRE => 92);
	my %skillHandles = reverse %skillIDs;
	sub new {
		my ($class, %args) = @_;
		die "No valid skill identifier specified.\n" unless $args{auto} || $args{handle} || $args{idn};
		return bless \%args, $class;
	}
	sub getHandle {
		return $_[0]{auto} || $_[0]{handle} || $skillHandles{$_[0]{idn}};
	}
	sub getSP { 40 }
	sub getIDN { return $_[0]{idn} || $skillIDs{$_[0]->getHandle} }
	sub lookupIDNByHandle { return $skillIDs{$_[0]} }
	$INC{'Skill.pm'} = __FILE__;

	package Log;
	use Exporter 'import';
	our @EXPORT_OK = qw(message warning error);
	sub message { push @SafetyWallTest::OpenKore::messages, $_[0] }
	sub warning { message(@_) }
	sub error { die $_[0] }
	$INC{'Log.pm'} = __FILE__;

	package SafetyWallTest::Actor;
	sub position { { x => $_[0]{x}, y => $_[0]{y} } }
	sub statusActive { $_[0]{statuses}{$_[1]} }
	sub getSkillLevelByHandle { $_[0]{wallLevel} }
	sub inventory { $_[0] }
	sub getByNameID { $_[0]{gems} ? { amount => $_[0]{gems} } : undef }
	sub move {
		unshift @Globals::ai_seq, 'move';
		unshift @Globals::ai_seq_args, { x => $_[1], y => $_[2] };
	}

	package SafetyWallTest::Field;
	sub baseName { 'fixture' }
	sub isWalkable { SafetyWallTest::OpenKore::hug_walkable($_[1], $_[2]) }
	sub checkPathFree { $_[0]->isWalkable(@{ $_[2] }{qw(x y)}) }
	sub isWater { 0 }

	package SafetyWallTest::ActorList;
	sub getItems { $_[0] }
	sub getByID {
		my ($self, $id) = @_;
		my ($actor) = grep { $_->{ID} eq $id } @$self;
		return $actor;
	}
}

sub startEncounter {
	my (%args) = @_;
	$pluginCallbacks{unload}->() if $pluginCallbacks{unload};
	%settings = (monster_0 => 3975, %{ $args{settings} || {} });
	%hooks = ();
	%pluginCallbacks = ();
	$controlFile = 'control/smarterSafetyWall.txt';
	@messages = ();
	$Globals::accountID = 'char';
	$Globals::char = bless { x => 5, y => 9, sp => 120, int => 50, lv => 70, sp_max => 400,
		wallLevel => 10, gems => 5, %{ $args{char} || {} } }, 'SafetyWallTest::Actor';
	my $monster = bless { ID => 'boss', nameID => 3975, x => 6, y => 9, dmgToYou => 100,
		%{ $args{monster} || {} } }, 'SafetyWallTest::Actor';
	$Globals::monstersList = bless [$monster], 'SafetyWallTest::ActorList';
	$Globals::field = bless {}, 'SafetyWallTest::Field';
	%Globals::spells = ();
	%Globals::config = (attackSkillSlot_0 => 'WZ_WATERBALL', useSelf_skill_0 => 'AL_HEAL');
	@Globals::ai_seq = ();
	@Globals::ai_seq_args = ();
	return $monster;
}

sub hook {
	my ($name, $args) = @_;
	$args = { state => AI::AUTO } if $name eq 'AI_start' && !$args;
	$hooks{$name}->($name, $args) if $hooks{$name};
	return $args && $args->{return};
}

sub messages { return @messages }

1;
