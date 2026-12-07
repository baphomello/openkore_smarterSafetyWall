use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

my $now = 100;
no warnings 'redefine';
local *SafetyWall::Plugin::time = sub { $now };
startEncounter(settings => { pattern => 'around', monster_0_hits => 8, guard => 'none' });
my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
$plugin->load;
for my $wall ([current => 5, 9], [replacement => 5, 8]) {
	$Globals::spells{$wall->[0]} = { ID => $wall->[0], sourceID => 'char', type => 0x7e,
		pos => { x => $wall->[1], y => $wall->[2] }, lvl => 10 };
}
push @$Globals::monstersList, bless { ID => 'ranged', nameID => 1048,
	x => 10, y => 9, dmgToYou => 1 }, 'SafetyWallTest::Actor';
hook('AI_start');
for (1 .. 8) {
	$now += .12;
	hook('packet_attack', { sourceID => 'ranged', targetID => 'char', dmg => 1, type => 0 });
}
$now += .2;
hook('AI_start');
is(AI::action(), 'move', 'an untouched replacement remains available under heavy pressure');
is_deeply(AI::args(), { x => 5, y => 8 }, 'the first step uses the replacement');
$Globals::char->{walking} = 1;
$Globals::char->{pos_to} = { x => 5, y => 8 };
hook('packet/character_moves', {});
AI::dequeue();
$Globals::char->{walking} = 0;
$Globals::char->{y} = 8;
$now += .2;
hook('AI_start');
is(AI::action(), '', 'the previously occupied wall is not immediately reused under the same pressure');

hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0, type => 0 }) for 1 .. 6;
$now += 6;
hook('AI_start');
is(AI::action(), 'move', 'a visited wall can be reused when pressure falls and the current wall is spent');
is_deeply(AI::args(), { x => 5, y => 9 }, 'the still-valid previous wall remains eligible');

done_testing;
