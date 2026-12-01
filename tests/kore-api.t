use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook messages);
use SafetyWall::Kore;
use SafetyWall::Plugin;

startEncounter(char => { gems => 0, wallLevel => 7 });
my $kore = SafetyWall::Kore->new;
is($kore->wallLevel(10), 7, 'the cast level is capped at the learned level');
ok(!$kore->canCast(7), 'missing gemstones yield to OpenKore');
ok($kore->canCast(7, 0, 1), 'an explicit exemption allows a request without gems');
$Globals::char->{statuses}{EFST_INTOABYSS} = 1;
ok($kore->canCast(7), 'Into the Abyss exempts the gemstone requirement');
$Globals::char->{statuses}{EFST_HEALTHSTATE_SILENCE} = 1;
ok(!$kore->canCast(7, 1), 'a known silence persists in the guard feasibility check');
delete $Globals::char->{statuses}{EFST_HEALTHSTATE_SILENCE};
$Globals::char->{statuses}{EFST_POSTDELAY} = 1;
ok(!$kore->canCast(7), 'the global delay prevents sending a cast');
ok($kore->canCast(7, 1), 'a feasible action can wait for the global delay');
$Globals::char->{statuses}{MG_SAFETYWALL_DELAY} = 1;
ok(!$kore->canCast(7, 1), 'a Safety Wall cooldown does not claim protection');
$Globals::char->{statuses} = {};
$Globals::char->{sp} = 0;
ok(!$kore->canCast(7, 0, 1), 'the gemstone exemption still requires SP');

subtest 'startup with an older OpenKore refuses only the plugin' => sub {
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	{
		no warnings 'redefine';
		local *Utils::actorFinishedMovement;
		local *SafetyWall::Plugin::error = sub { Log::message(@_) };
		ok(!$plugin->load, 'the plugin declines to load without the movement API');
		ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
			'OpenKore still controls its own skill slots');
		ok(!keys %SafetyWallTest::OpenKore::hooks, 'no runtime hooks are registered');
		like(join('', messages()), qr/1c49aede4.*actorFinishedMovement/, 'the error identifies the required revision and API');
	}
	ok($plugin->load, 'the plugin starts when the movement API is available');
	like(join('', messages()), qr/\[smarterSafetyWall\] 0\.1\.0-beta:/, 'the startup log identifies the beta');
	$plugin->unload;
	done_testing;
};

done_testing;
