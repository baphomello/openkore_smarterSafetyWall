use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter);
use SafetyWall::Kore;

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

done_testing;
