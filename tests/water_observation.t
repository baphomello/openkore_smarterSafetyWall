use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;
use SafetyWall::Kore::Water;

no warnings 'redefine';
local *SafetyWallTest::Field::isWater = sub { 1 };
startEncounter();
my $water = SafetyWall::Kore::Water->new;
my $cell = { x => 5, y => 9 };

$water->failed(86, 0, 100);
$water->failed(86, 0, 101);
ok(!$water->concerned($cell, 101), 'two failures do not change the water preference');
$water->failed(86, 0, 102);
ok($water->concerned($cell, 102), 'repeated failures temporarily favor another cell');
ok(!$water->concerned($cell, 117), 'the uncertain observation expires');

$water->clear;
$water->failed(86, 0, 120);
$water->failed(86, 0, 121);
$water->success({ sourceID => 'char', skillID => 86 });
$water->failed(86, 0, 122);
ok(!$water->concerned($cell, 122), 'a successful cast resets the failure streak');

$water->clear;
$water->failed(86, 0, 130);
$water->failed(86, 0, 139);
$water->failed(86, 0, 148);
ok(!$water->concerned($cell, 148), 'failures spread over more than ten seconds do not form a burst');

sub loadPlugin {
	startEncounter(@_);
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	return $plugin;
}

sub attackAllowed {
	return hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
}

subtest 'a generic Water Ball failure does not prove that the cell is dry' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { 1 };
	loadPlugin(settings => { monster_0_pattern => 'around', monster_0_preferWater => 1, footing => 'water' });
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	hook('packet_skillfail', { skillID => 86, cause => 0 });
	ok(attackAllowed(), 'a generic failure does not prohibit a protected Water Ball');
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'one ambiguous failure does not force a replacement');
	done_testing;
};

subtest 'repeated Water Ball failures favor a replacement without blocking the skill' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { 1 };
	loadPlugin(settings => { monster_0_pattern => 'around', monster_0_preferWater => 1 });
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	ok(attackAllowed(), 'the cast fits on the initial wall');
	hook('packet_skillfail', { skillID => 86, cause => 0 }) for 1 .. 3;
	ok(attackAllowed(), 'the ambiguous failures do not prohibit the skill');
	ok(hook('checkSelfCondition', {prefix => 'useSelf_skill_0', return => 1}), 'Heal still belongs to OpenKore');
	$now += .2;
	hook('AI_start');
	is((AI::args() || {})->{skillHandle}, 'MG_SAFETYWALL', 'a wet replacement is queued');
	done_testing;
};

subtest 'uncertain water does not block combat when no replacement exists' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	local *SafetyWallTest::Field::isWater = sub { $_[1] == 5 && $_[2] == 9 };
	loadPlugin(settings => { monster_0_pattern => 'around', monster_0_preferWater => 1, footing => 'water' });
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	hook('packet_skillfail', { skillID => 86, cause => 0 }) for 1 .. 3;
	ok(attackAllowed(), 'Water Ball remains eligible on the map-water cell');
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'the plugin does not leave without an eligible replacement');
	done_testing;
};

done_testing;
