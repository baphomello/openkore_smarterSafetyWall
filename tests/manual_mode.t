use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'manual AI is not blocked by automatic wall management' => sub {
	my $mode = 1;
	no warnings 'redefine';
	local *AI::state = sub { $mode };
	my $boss = startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start', { state => $mode });
	is(AI::action(), '', 'the plugin does not schedule a wall in manual mode');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'the attack skill is not vetoed');
	ok(hook('checkMonsterAutoAttack', { monster => $boss, return => 1 }),
		'target selection is not vetoed');
	$mode = AI::AUTO;
	hook('AI_start', { state => $mode });
	is(AI::action(), 'skill_use', 'wall management resumes in automatic mode');
	done_testing;
};

done_testing;
