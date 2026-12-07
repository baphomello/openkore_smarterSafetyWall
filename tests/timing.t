use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";
use Test::More;
use SafetyWall::Timing;

my $timing = SafetyWall::Timing->new;
is($timing->attackRate(5), 0, 'no recent attacks');
$timing->recordAttack(0);
$timing->recordAttack(4);
is($timing->attackRate(5), 0.4, 'the five-second window includes its edge');
is($timing->attackRate(6), 0.5, 'the rate uses the time since the earliest retained attack');

my $sources = SafetyWall::Timing->new;
$sources->recordAttack(0, 1048);
$sources->recordAttack(1, undef);
$sources->recordAttack(5, 1097);
is_deeply([sort $sources->recentAttackTypes(5)], [sort qw(0 1048 1097)], 'recent attacker types include unknown sources and the window edge');
is_deeply([sort $sources->recentAttackTypes(5.1)], [sort qw(0 1097)], 'old attacker types expire');
$sources->resetEncounter;
is_deeply([$sources->recentAttackTypes(5.1)], [], 'map reset discards recent attacker types');

my $withoutTarget = SafetyWall::Timing->new;
$withoutTarget->recordAttack($_) for 0 .. 1000;
# Inspect retention before asking for a rate, since the query also prunes it.
is(scalar @{ $withoutTarget->{attackTimes} }, 6, 'recording alone retains only the last five seconds');
is($withoutTarget->attackRate(1000), 1.2, 'recording keeps the exact five-second boundary');

is($timing->lockSeconds('spell'), 4, 'unmeasured spells reserve four seconds');
$timing->sampleLock('spell', 10);
$timing->sampleLock('spell', 12);
$timing->sampleLock('other', 15);
$timing->sampleLock(undef, 16);
is($timing->lockSeconds('spell'), 5, 'repeated ticks preserve the first timestamp');
is($timing->lockSeconds('other'), 1, 'a different spell starts its own sample');

$timing->sampleLock('spell', 20);
$timing->sampleLock(undef, 31);
is($timing->lockSeconds('spell'), 5, 'an interrupted observation is ignored');

$timing->sampleLock('spell', 40);
$timing->resetEncounter;
$timing->sampleLock(undef, 49);
is($timing->lockSeconds('spell'), 5, 'resetting a lock preserves completed observations');

for my $i (1 .. 8) {
	$timing->sampleLock('spell', 50 + 2 * $i);
	$timing->sampleLock(undef, 51 + 2 * $i);
}
is($timing->lockSeconds('spell'), 1, 'only the last eight completed samples count');

my $placement = SafetyWall::Timing->new;
is($placement->wallConfirmationSeconds, 4, 'an unmeasured placement falls back to the wall lock');
$placement->recordWallConfirmation(.2);
$placement->recordWallConfirmation(.6);
$placement->recordWallConfirmation(-1);
$placement->recordWallConfirmation(11);
is($placement->wallConfirmationSeconds, 11, 'a confirmed slow placement is retained');
$placement->resetEncounter;
is($placement->wallConfirmationSeconds, 11, 'completed confirmations survive a map change');
$placement->recordWallConfirmation(.3) for 1 .. 8;
is($placement->wallConfirmationSeconds, .3, 'only the last eight wall confirmations remain');

done_testing;
