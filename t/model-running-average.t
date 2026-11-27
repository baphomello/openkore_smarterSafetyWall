use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..";

use Test::More;
use MvpTactician::Model::RunningAverage;

my $average = MvpTactician::Model::RunningAverage->new(capacity => 3);
is($average->count, 0, 'starts empty');
is($average->mean, undef, 'has no mean without samples');

$average->add(1)->add(2)->add(3);
is($average->count, 3, 'keeps every sample up to the capacity');
is($average->mean, 2, 'averages the samples');

$average->add(10);
is($average->count, 3, 'drops the oldest sample past the capacity');
is($average->mean, 5, 'averages only the most recent samples');

$average->add(0.5);
is($average->mean, 4.5, 'accepts fractional values');

ok(!eval { MvpTactician::Model::RunningAverage->new(capacity => 0); 1 }, 'rejects a zero capacity');
ok(!eval { MvpTactician::Model::RunningAverage->new; 1 }, 'rejects a missing capacity');
ok(!eval { $average->add('fast'); 1 }, 'rejects a non-numeric sample');
is($average->count, 3, 'a rejected sample changes nothing');

done_testing;
