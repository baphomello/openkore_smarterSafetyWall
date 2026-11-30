use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWall::Planner;
use SafetyWallTest::Planner qw(wall state_with is_action);

my $planner = SafetyWall::Planner->new(pattern => 'kite');
my $kite = sub { return $planner->decide(state_with(@_)) };
my $ready = wall(4, 1);

ok(!eval { SafetyWall::Planner->new(pattern => 'zigzag') }, 'an unknown pattern is refused');
ok(!eval { SafetyWall::Planner->new(pattern => '0') }, 'a numeric false value is still an invalid pattern');
is(SafetyWall::Planner->new->pattern, 'kite', 'kite is the default pattern');

# When to act
is($kite->(threat => undef), undef, 'no listed monster, nothing to do');
is($kite->(threat => { x => 3, y => 11 }), undef, 'a listed monster beyond distance leaves the walls alone');
is_action($kite->(threat => { x => 3, y => 10 }, walls => []), 'wall', { x => 3, y => 1 },
	'one within distance (9 by default) gets the first wall before the fight starts');
is(SafetyWall::Planner->new(dist => 2)->decide(state_with(threat => { x => 3, y => 4 }, walls => [])), undef, 'distance is honored');

# One wall ahead
is($kite->(), undef, 'a fresh wall does not get a replacement');
is($kite->(hits => 60, walls => [wall(3, 1, age => 24.9, attacks => 29)]), undef,
	'under half of both limits the replacement waits');
my $timeHalf = $kite->(hits => 60, walls => [wall(3, 1, age => 25)]);
is_action($timeHalf, 'wall', { x => 4, y => 1 }, 'half the duration is enough on its own');
like($timeHalf->{reason}, qr/ahead of time/, 'and says why');
is_action($kite->(hits => 60, walls => [wall(3, 1, attacks => 30)]), 'wall', { x => 4, y => 1 },
	'half the configured hit budget is enough on its own');
is($kite->(walls => [wall(3, 1, attacks => 5)]), undef, 'five hits are below half the default budget of 11');
is($kite->(walls => [wall(3, 1, age => 25), $ready]), undef, 'with one ready nothing more is cast');
is($kite->(walls => [wall(3, 1, age => 25)], canCast => 0), undef, 'no SP or gems: no wall ahead');
is($kite->(walls => [wall(3, 1, attacks => 6)], attackRate => 1, castSeconds => 3), undef,
	'a wall that would wear out during the cast keeps the character instead');
is_action($kite->(walls => [wall(3, 1, attacks => 6)], attackRate => 1, castSeconds => 1), 'wall', { x => 4, y => 1 },
	'a short cast still fits');

# Hits before moving on: the step's expected attacks plus spareHits (2)
is($kite->(walls => [wall(3, 1, attacks => 7), $ready]), undef, 'a wall with 4 hits left is kept (1 for the step + 2 + the last)');
is_action($kite->(walls => [wall(3, 1, attacks => 8), $ready]), 'move', { x => 4, y => 1 }, 'with 3 left the character steps onto the ready wall');
like($kite->(walls => [wall(3, 1, attacks => 8), $ready])->{reason}, qr/8 of 11 attacks/, 'and says why');
is_action($kite->(walls => [wall(3, 1, attacks => 8)]), 'wall', { x => 4, y => 1 }, 'with none ready one is cast now');
is_action($kite->(walls => [wall(3, 1, attacks => 1), $ready], hits => 4), 'move', undef, 'the configured hits win over the default');
is($kite->(walls => [wall(3, 1, attacks => 9), $ready], hits => 15), undef, 'a monster that often misses keeps the wall longer');
is(SafetyWall::Planner->new(spareHits => 0)->decide(state_with(walls => [wall(3, 1, attacks => 8), $ready])), undef, 'spareHits is honored');
is_action($kite->(walls => [wall(3, 1, attacks => 8), wall(4, 1, attacks => 8)], hits => 11),
	'wall', { x => 4, y => 2 }, 'a spent neighbor is no refuge, and its cell stays taken');

# The step reserve follows the current attack rate
is($kite->(walls => [wall(3, 1, attacks => 5), $ready], attackRate => 2), undef, 'at 2 attacks/s a wall with 6 left is kept (3 for the step + 2)');
is_action($kite->(walls => [wall(3, 1, attacks => 6), $ready], attackRate => 2), 'move', undef, 'one with 5 left is left');
is($kite->(walls => [wall(3, 1, attacks => 8), $ready], attackRate => 0), undef, 'with nothing attacking only spareHits are kept in reserve');
is_action($kite->(walls => [wall(3, 1, attacks => 4), $ready], attackRate => 3), 'move', undef, 'a swarm (3 attacks/s) wears a wall out after 4');

# The gate on OpenKore's guarded skills: covers(state, lock seconds)
my $covers = sub { my $seconds = shift; return $planner->covers(state_with(@_), $seconds) };
ok($covers->(4, threat => undef), 'no listed monster: nothing to guard');
ok(!$covers->(4, threat => { x => 3, y => 11 }, walls => []), 'a listed monster out of reach still needs a wall: it walks up during a lock');
ok($covers->(4, threat => { x => 3, y => 11 }, walls => [wall(3, 1), $ready]), 'and a fresh wall covers it');
ok($covers->(4, walls => [wall(3, 1, attacks => 1), $ready], attackRate => 1.3), 'a boss alone (1.3/s) leaves room for a 4 s Water Ball on a fresh wall');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 1)], attackRate => 1.3, castSeconds => 2),
	'without a wall ready ahead the lock must also cover a Safety Wall cast');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 4), $ready], attackRate => 1.3), 'not once the wall is partly used');
ok($covers->(1, walls => [wall(3, 1, attacks => 4), $ready], attackRate => 1.3), 'which still covers a short cast');
ok(!$covers->(4, walls => [wall(3, 1), $ready], attackRate => 3), 'a swarm makes even a fresh wall too short for a volley');
ok(!$covers->(4, walls => [wall(3, 1, attacks => 8), $ready]), 'a spent wall covers nothing');
ok(!$covers->(4, walls => [wall(3, 1, age => 41), $ready]), 'nor one that runs out during the lock and the step');
ok($covers->(4, walls => [wall(3, 1, age => 40), $ready]), 'one that outlasts them does');
ok(!$covers->(4, walls => [$ready]), 'nor a wall next to the character');
ok(!$covers->(4, walls => []), 'no wall: no lock');

# A stopped monster skill (Mammonite...) drains the wall's pool
is_action($kite->(walls => [wall(3, 1, attacks => 1, skillAttacks => 1), $ready]), 'move', { x => 4, y => 1 },
	'a wall that stopped a skill is left at once');
is($kite->(walls => [wall(3, 1, attacks => 1, skillAttacks => 1)]), undef,
	'without a replacement an early skill hit does not bypass the halfway gate');
is_action($kite->(walls => []), 'wall', { x => 3, y => 1 }, 'after the wall disappears a fresh wall goes underneath');
ok(!$planner->covers(state_with(walls => [wall(3, 1, skillAttacks => 1), $ready]), 1), 'and covers no lock');

# Time before moving on: the step plus secondsBeforeExpiry
is_action($kite->(walls => [wall(3, 1, age => 45), $ready]), 'move', undef, 'a wall with 5 s left is left');
like($kite->(walls => [wall(3, 1, age => 45)])->{reason}, qr/5 s left/, 'and says why');
is($kite->(walls => [wall(3, 1, age => 44), $ready]), undef, 'a wall with 6 s left is kept');
is_action(SafetyWall::Planner->new(expiryMargin => 8)->decide(state_with(walls => [wall(3, 1, age => 41), $ready])),
	'move', undef, 'secondsBeforeExpiry is honored');

# Cannot cast
is($kite->(walls => [wall(3, 1, attacks => 8)], canCast => 0), undef, 'no SP or gems: no wall');
is_action($kite->(walls => [wall(3, 1, attacks => 8), $ready], canCast => 0), 'move', { x => 4, y => 1 }, 'but a wall already up is still used');
is($kite->(walls => [wall(4, 1)], threat => { x => 4, y => 1 }, canCast => 0), undef, 'a wall under the monster is not stepped onto');

done_testing;
