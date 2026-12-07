use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook messages);
use SafetyWall::Kore;
use SafetyWall::Plugin;

for my $skill ([MG_SAFETYWALL => 12], [MG_COLDBOLT => 14], [MG_FIREBOLT => 19],
	[MG_LIGHTNINGBOLT => 20], [WZ_WATERBALL => 86], [WZ_STORMGUST => 89], [WZ_QUAGMIRE => 92]) {
	my ($handle, $id) = @$skill;
	is(Skill->new(auto => $handle)->getIDN, $id, "$handle has its OpenKore skill ID");
	is(Skill->new(idn => $id)->getHandle, $handle, "$id resolves to its OpenKore skill handle");
}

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
for my $status (qw(BODYSTATE_STUN EFST_BODYSTATE_STUN BODYSTATE_FREEZING
	EFST_BODYSTATE_FREEZING BODYSTATE_SLEEP EFST_BODYSTATE_SLEEP
	BODYSTATE_STONECURSE EFST_BODYSTATE_STONECURSE)) {
	$Globals::char->{statuses}{$status} = 1;
	ok(!$kore->canCast(7, 1, 1), "$status prevents a Safety Wall request");
	delete $Globals::char->{statuses}{$status};
}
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

subtest 'the native empty AI queue is idle without warnings' => sub {
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	ok($plugin->load, 'the plugin loads before the first AI cycle');
	no warnings 'redefine';
	local *AI::action = sub { $Globals::ai_seq[0] };
	my @warnings;
	{
		local $SIG{__WARN__} = sub { push @warnings, @_ };
		hook('AI_start');
	}
	is_deeply(\@warnings, [], 'an empty queue is a normal AI state');
	is(AI::action(), 'skill_use', 'the idle character can prepare its wall');
	$plugin->unload;
	done_testing;
};

done_testing;
