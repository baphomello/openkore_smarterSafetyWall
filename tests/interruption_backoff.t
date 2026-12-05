use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use SafetyWall::Transition;

my $transition = SafetyWall::Transition->new;
my $state = { me => { x => 5, y => 9 }, walking => 0, walls => [] };
my $step = { type => 'move', x => 5, y => 8 };
my $now = 100;

for my $delay (0, .5, 1, 2, 4, 4) {
	$transition->start($step, $state, $now);
	$transition->moveStarted({ x => 5, y => 8 }, $now);
	ok($transition->moveInterrupted({ x => 5, y => 9 }, $now), 'the interrupted step is released');
	if ($delay) {
		ok($transition->coolingOff($state, $now + $delay - .01), "waits up to $delay seconds");
	}
	ok(!$transition->coolingOff($state, $now + $delay), "retry is available after $delay seconds");
	$now += $delay + .1;
}

$transition->start($step, $state, $now);
$transition->moveStarted({ x => 5, y => 8 }, $now);
$transition->advance({ %$state, me => { x => 5, y => 8 } }, $now);
$transition->start($step, $state, $now);
$transition->moveStarted({ x => 5, y => 8 }, $now);
ok($transition->moveInterrupted({ x => 5, y => 9 }, $now), 'a later step can be interrupted');
ok(!$transition->coolingOff($state, $now), 'arrival resets the interruption delay');

done_testing;
