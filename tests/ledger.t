use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use SafetyWall::Ledger;

my $ledger = SafetyWall::Ledger->new;
is_deeply($ledger->walls(0), [], 'starts with no walls');

$ledger->sync([{ id => 'a', x => 3, y => 1, level => 10 }], 100);
my ($wall) = @{ $ledger->walls(103) };
is($wall->{age}, 3, 'age counts from the first sync that saw the wall');
is($wall->{attacks}, 0, 'a new wall has taken no attacks');

$ledger->attacked({ x => 3, y => 1 }, 0) for 1 .. 4;
$ledger->attacked({ x => 3, y => 1 }, 650);
$ledger->attacked({ x => 9, y => 9 }, 0);
($wall) = @{ $ledger->walls(104) };
is($wall->{attacks}, 4, 'zero-damage attacks on the wall count; landed damage and attacks elsewhere do not');

$ledger->sync([{ id => 'a', x => 3, y => 1, level => 10 }, { id => 'b', x => 4, y => 1, level => 10 }], 105);
my %walls = map { $_->{id} => $_ } @{ $ledger->walls(106) };
is($walls{a}{age}, 6, 'an existing wall keeps its first-seen time');
is($walls{b}{age}, 1, 'a second wall gets its own');

$ledger->sync([{ id => 'b', x => 4, y => 1, level => 10 }], 107);
is_deeply([map { $_->{id} } @{ $ledger->walls(107) }], ['b'], 'a wall that is gone is forgotten');
$ledger->attacked({ x => 3, y => 1 }, 0);
is($ledger->walls(107)->[0]{attacks}, 0, 'attacks on its old cell no longer count');

my $skilled = SafetyWall::Ledger->new;
$skilled->sync([{ id => 'c', x => 1, y => 1, level => 10 }], 0);
$skilled->attacked({ x => 1, y => 1 }, 0);
$skilled->attacked({ x => 1, y => 1 }, 0, 1);
$skilled->attacked({ x => 1, y => 1 }, 900, 1);
my ($hit) = @{ $skilled->walls(1) };
is($hit->{attacks}, 2, 'a stopped skill counts as an attack');
is($hit->{skillAttacks}, 1, 'and on its own; a skill that landed does not');

my $adopted = SafetyWall::Ledger->new;
$adopted->sync([{ id => 'prior', x => 4, y => 1, level => 10 }], 100, inherited => 1);
is($adopted->walls(100)->[0]{age}, 25, 'a wall inherited at load starts halfway through its expected life');
$adopted->sync([{ id => 'prior', x => 4, y => 1, level => 10 }], 103, inherited => 1);
is($adopted->walls(103)->[0]{age}, 28, 'reloading does not restart the estimate for a previously adopted wall');

done_testing;
