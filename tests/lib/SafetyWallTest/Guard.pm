package SafetyWallTest::Guard;

use strict;
use warnings;
use Exporter 'import';
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

our @EXPORT_OK = qw(wallFight);

sub wallFight {
	my (%settings) = @_;
	my $boss = startEncounter(settings => { pattern => 'around', monster_0_hits => 20, %settings });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{current} = { ID => 'current', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 8 }, lvl => 10 };
	hook('AI_start');
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0 }) for 1 .. 9;
	@Globals::ai_seq = ('attack');
	@Globals::ai_seq_args = ({ ID => 'boss', attackMethod => {} });
	return $boss;
}

1;
