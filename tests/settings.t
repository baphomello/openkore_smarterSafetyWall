use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use File::Spec;
use File::Temp qw(tempdir);
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter messages);
use SafetyWallTest::Planner qw(wall state_with is_action);
use SafetyWall::Settings;

sub loadSettings {
	startEncounter(settings => $_[0]);
	return SafetyWall::Settings->load('fixture');
}

for my $case (
	[{ disance => 9 }, qr/unknown setting 'disance'/],
	[{ distance => -1 }, qr/distance must be a positive integer/],
	[{ secondsBeforeExpiry => -0.5 }, qr/secondsBeforeExpiry must be a non-negative number/],
	[{ spareHits => 1.5 }, qr/spareHits must be a non-negative integer/],
	[{ wallHug => 2 }, qr/wallHug must be 0 or 1/],
	[{ level => 11 }, qr/level must be between 1 and 10/],
	[{ footing => 'Water' }, qr/footing must be 'water'/],
	[{ gemstone => 'always' }, qr/gemstone must be 'auto' or 'none'/],
	[{ recovery => 'fast' }, qr/recovery must be return, cast, or auto/],
	[{ guard => 'WZ_WATERBAL' }, qr/unknown guard skill 'WZ_WATERBAL'/],
	[{ bypassSkills => 'WZ_WATERBAL' }, qr/unknown bypassSkills skill 'WZ_WATERBAL'/],
	[{ skillLock_0 => 'WZ_WATERBAL', skillLock_0_seconds => 2 }, qr/unknown skillLock skill/],
	[{ skillLock_0 => 'WZ_WATERBALL', skillLock_0_seconds => 0 }, qr/seconds must be a positive number/],
	[{ skillLock_0 => 'WZ_WATERBALL' }, qr/seconds must be a positive number/],
	[{ skillLock_0 => 'WZ_WATERBALL', skillLock_0_seconds => 1,
		skillLock_1 => 'WZ_WATERBALL', skillLock_1_seconds => 2 }, qr/appears more than once/],
	[{ monster_0_hitz => '99' }, qr/monster 3975: unknown setting 'hitz'/],
	[{ monster_0_hits => 0 }, qr/monster 3975: hits must be a positive integer/],
	[{ monster_0_damage => 'heavy' }, qr/monster 3975: damage must be a non-negative integer/],
	[{ monster_0_skillDamage => -1 }, qr/monster 3975: skillDamage must be a non-negative integer/],
	[{ monster_0_holdCells => 0 }, qr/monster 3975: holdCells must be a positive integer/],
	[{ monster_0_wallDistance => -1 }, qr/monster 3975: wallDistance must be a non-negative integer/],
	[{ monster_0_holdAnchor => '1 x' }, qr/monster 3975: holdAnchor must be two non-negative coordinates/],
	[{ monster_0_preferWater => 2 }, qr/monster 3975: preferWater must be 0 or 1/],
	[{ monster_0_recovery => 'fast' }, qr/monster 3975: recovery must be return, cast, or auto/],
	[{ monster_1 => 3975 }, qr/monster 3975 appears more than once/],
	[{ distance => 0, wallHug => 2 }, qr/distance must be a positive integer/],
) {
	eval { loadSettings($case->[0]) };
	like($@, $case->[1], "$case->[1]");
}

my $valid = loadSettings({ guard => 'WZ_WATERBALL, WZ_STORMGUST', footing => 'water',
	secondsBeforeExpiry => '1.5', monster_0_hits => 100 });
is($valid->{monsters}{3975}{hits}, 100, 'the existing profile values load');
ok($valid->{guard}{WZ_STORMGUST} && $valid->{waterOnly}, 'valid guard handles and water footing load');
is_deeply($valid->{bypassSkills}, { 14 => 1, 19 => 1, 20 => 1 }, 'the default bypass skills resolve to OpenKore IDs');

my $boundaries = loadSettings({ secondsBeforeExpiry => 0, spareHits => 0, level => 1,
	wallHug => 0, gemstone => 'auto', monster_0_hits => 1, monster_0_damage => 0, monster_0_skillDamage => 0 });
is($boundaries->{monsters}{3975}{hits}, 1, 'minimum attack budget is accepted');
ok(!$boundaries->{withoutGemstone}, 'automatic gemstone checks remain enabled');

my $recoveryState = state_with(walls => [wall(4, 1)], engaged => 1);
my $globalRecovery = loadSettings({ recovery => 'cast', monster_0_pattern => 'around' });
is_action($globalRecovery->{monsters}{3975}{planner}->decide($recoveryState), 'wall', { x => 3, y => 1 },
	'a monster-specific pattern inherits global recovery');
my $monsterRecovery = loadSettings({ recovery => 'cast', monster_0_pattern => 'around', monster_0_recovery => 'return' });
is_action($monsterRecovery->{monsters}{3975}{planner}->decide($recoveryState), 'move', { x => 4, y => 1 },
	'a monster can override global recovery');

{
	no warnings 'redefine';
	local *SafetyWall::Settings::parseConfigFile = sub { $_[1]{monster_0} = 3975; return 0 };
	eval { SafetyWall::Settings->load('fixture') };
	like($@, qr/Cannot parse the settings file/, 'a parser error rejects even a partially valid profile');
}

subtest 'control settings have priority with a legacy migration path' => sub {
	my $folder = tempdir(CLEANUP => 1);
	my $legacy = File::Spec->catfile($folder, 'smarterSafetyWall.txt');
	open my $file, '>', $legacy or die $!;
	close $file;
	local $SafetyWallTest::OpenKore::controlFile = 'custom/control/smarterSafetyWall.txt';
	is(SafetyWall::Settings->locate($folder), $SafetyWallTest::OpenKore::controlFile, 'use the active OpenKore control directory');
	$SafetyWallTest::OpenKore::controlFile = undef;
	is(SafetyWall::Settings->locate($folder), $legacy, 'read the previous settings if migration is pending');
	like(join('', messages()), qr/Move .*smarterSafetyWall\.txt.*control/i, 'give the migration destination');
	unlink $legacy or die $!;
	eval { SafetyWall::Settings->locate($folder) };
	like($@, qr/copy .*smarterSafetyWall\.example\.txt/i, 'a fresh install points to the sample');
	done_testing;
};

my $noGuard = loadSettings({guard => 'none', gemstone => 'none'});
is_deeply($noGuard->{guard}, {}, 'none disables the optional skill guard');
ok($noGuard->{withoutGemstone}, 'a server profile can opt out of the local gemstone requirement');
my $noBypass = loadSettings({ bypassSkills => 'none' });
is_deeply($noBypass->{bypassSkills}, {}, 'the server profile can conservatively classify every incoming skill');

my $trailing = loadSettings({guard => 'WZ_WATERBALL, WZ_STORMGUST,  '});
is_deeply($trailing->{guard}, {WZ_WATERBALL => 1, WZ_STORMGUST => 1}, 'one trailing comma is accepted');

done_testing;
