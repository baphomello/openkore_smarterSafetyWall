use strict;
use warnings;

use FindBin;
use Test::More;

# The plugin glue calls the adapter by name; a method lost in an edit only
# shows up at run time inside OpenKore, so compare the two files' names.
sub slurp { local $/; open my $fh, '<', "$FindBin::Bin/../SafetyWall/$_[0]" or die $!; return <$fh> }

my $plugin = slurp('Plugin.pm');
my %defined = map { $_ => 1 } slurp('Kore.pm') =~ /^sub (\w+)/mg;
my %called = map { $_ => 1 } $plugin =~ /\$(?:self->\{)?kore\}?->(\w+)/g;
ok(%called, 'the plugin calls the adapter');
ok($defined{$_}, "SafetyWall::Kore defines $_") for sort keys %called;

done_testing;
