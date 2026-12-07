use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

subtest 'a confirmed cast includes its observed post-delay' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter(char => { attack_delay => 400 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 100 });
	$now = 100.1;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89 });
	$Globals::char->{statuses}{EFST_POSTDELAY} = 1;
	$now = 100.6;
	hook('AI_start');
	ok($plugin->{kore}->busy, 'the post-delay keeps defense waiting');
	for my $time (101, 102, 103) {
		$now = $time;
		hook('AI_start');
	}
	$now = 104;
	delete $Globals::char->{statuses}{EFST_POSTDELAY};
	hook('AI_start');
	cmp_ok($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), '>=', 4,
		'the observed lock starts with the server cast and ends after the post-delay');
	$plugin->unload;
	done_testing;
};

subtest 'an unobserved short cast does not replace the unknown lock with its cast time' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter(char => { attack_delay => 400 });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('packet/skill_cast', { sourceID => 'char', targetID => 'boss', skillID => 89, wait => 100 });
	$now = 100.1;
	hook('packet_skilluse', { sourceID => 'char', targetID => 'boss', skillID => 89 });
	$now = 101;
	hook('AI_start');
	is($plugin->{encounter}->lockSeconds('WZ_STORMGUST'), 4,
		'the default remains until the complete lock is observed');
	$plugin->unload;
	done_testing;
};

done_testing;
