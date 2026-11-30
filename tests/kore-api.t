use strict;
use warnings;

use FindBin;
use Test::More;

# Compare the OpenKore-facing calls across the production modules.
sub slurp {
	my ($file) = @_;
	local $/;
	open my $fh, '<', "$FindBin::Bin/../SafetyWall/$file" or die $!;
	return <$fh>;
}

my $integration = join "\n", map { slurp($_) } qw(Plugin.pm Encounter.pm);
my $adapter = join "\n", map { slurp($_) } qw(Kore.pm Kore/Threats.pm);
my %defined = map { $_ => 1 } $adapter =~ /^sub (\w+)/mg;
my %called = map { $_ => 1 } $integration =~ /\$(?:self->\{)?kore\}?->(\w+)/g;

ok(%called, 'the plugin uses the OpenKore adapter');
ok($defined{$_}, "the OpenKore adapter defines $_") for sort keys %called;

done_testing;
