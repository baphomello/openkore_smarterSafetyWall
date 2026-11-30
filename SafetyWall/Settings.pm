package SafetyWall::Settings;

use strict;
use warnings;

use FileParsers qw(parseConfigFile);
use SafetyWall::Planner;

sub load {
	my ($class, $path) = @_;
	my %settings;
	die "Cannot read $path; the plugin stays off.\n" unless eval { parseConfigFile($path, \%settings); 1 };
	for (values %settings) { $_ = undef if defined $_ && $_ eq '' }

	my %options = (
		dist         => $settings{distance},
		expiryMargin => $settings{secondsBeforeExpiry},
		spareHits    => $settings{spareHits},
		wallHug      => $settings{wallHug},
	);
	my $default = SafetyWall::Planner->new(%options, pattern => $settings{pattern});
	my %monsters;
	for (my $i = 0; exists $settings{"monster_$i"}; $i++) {
		my $id = $settings{"monster_$i"};
		my $pattern = $settings{"monster_${i}_pattern"};
		my $hits = $settings{"monster_${i}_hits"};
		die "monster $id: hits must be a positive integer\n" if defined $hits && $hits !~ /^[1-9][0-9]*$/;

		my %overrides = map { $_ => $settings{"monster_${i}_$_"} } qw(wallDistance holdCells holdAnchor preferWater);
		my $planner = $default;
		if (grep { defined } ($pattern, values %overrides)) {
			$planner = eval { SafetyWall::Planner->new(%options, %overrides, pattern => $pattern // $settings{pattern}) };
			die "monster $id: $@" unless $planner;
		}
		$monsters{$id} = {
			planner     => $planner,
			hits        => $hits,
			damage      => $settings{"monster_${i}_damage"},
			skillDamage => $settings{"monster_${i}_skillDamage"},
		};
	}
	my %guard = map { $_ => 1 } split /\s*,\s*/, $settings{guard} // 'WZ_WATERBALL';
	return {
		planner   => $default,
		monsters  => \%monsters,
		guard     => \%guard,
		level     => $settings{level},
		waterOnly => scalar grep { $_ eq 'water' } split /\s*,\s*/, $settings{footing} || '',
	};
}

1;
