use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use File::Spec;
use File::Temp qw(tempdir);
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter messages);
use SafetyWall::Settings;

sub loadSettings {
	startEncounter(settings => $_[0]);
	return SafetyWall::Settings->load('fixture');
}

for my $case (
	[{ disance => 9 }, qr/unknown setting 'disance'/],
	[{ distance => -1 }, qr/distance must be a positive integer/],
	[{ wallHug => 2 }, qr/wallHug must be 0 or 1/],
	[{ level => 11 }, qr/level must be between 1 and 10/],
	[{ footing => 'Water' }, qr/footing must be 'water'/],
	[{ guard => 'WZ_WATERBAL' }, qr/unknown guard skill 'WZ_WATERBAL'/],
	[{ monster_0_hitz => '99' }, qr/monster 3975: unknown setting 'hitz'/],
	[{ monster_0_damage => 'heavy' }, qr/monster 3975: damage must be a non-negative integer/],
	[{ monster_1 => 3975 }, qr/monster 3975 appears more than once/],
) {
	eval { loadSettings($case->[0]) };
	like($@, $case->[1], "$case->[1]");
}

my $valid = loadSettings({ guard => 'WZ_WATERBALL, WZ_STORMGUST', footing => 'water',
	secondsBeforeExpiry => '1.5', monster_0_hits => 100 });
is($valid->{monsters}{3975}{hits}, 100, 'the existing profile values load');
ok($valid->{guard}{WZ_STORMGUST} && $valid->{waterOnly}, 'valid guard handles and water footing load');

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

my $trailing = loadSettings({guard => 'WZ_WATERBALL, WZ_STORMGUST,  '});
is_deeply($trailing->{guard}, {WZ_WATERBALL => 1, WZ_STORMGUST => 1}, 'one trailing comma is accepted');

done_testing;
