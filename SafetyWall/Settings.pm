package SafetyWall::Settings;

use strict;
use warnings;

use File::Spec;
use FileParsers qw(parseConfigFile);
use Log qw(warning);
use Settings ();
use Skill ();
use SafetyWall::Planner;

use constant FILE => 'smarterSafetyWall.txt';
use constant SAMPLE => 'smarterSafetyWall.example.txt';

my @globalChecks = (
	[distance => qr/\A[1-9][0-9]*\z/, 'a positive integer'],
	[secondsBeforeExpiry => qr/\A(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)\z/, 'a non-negative number'],
	[spareHits => qr/\A[0-9]+\z/, 'a non-negative integer'],
	[wallHug => qr/\A[01]\z/, '0 or 1'],
	[level => qr/\A(?:[1-9]|10)\z/, 'between 1 and 10'],
	[footing => qr/\Awater\z/, "'water' or empty"],
	[gemstone => qr/\A(?:auto|none)\z/, "'auto' or 'none'"],
	[recovery => qr/\A(?:return|cast|auto)\z/, "return, cast, or auto"],
);
my @damageKeys = qw(damage skillDamage);
my @plannerKeys = qw(wallDistance holdCells holdAnchor preferWater recovery);
my %global = map { $_ => 1 } (qw(pattern guard bypassSkills), map { $_->[0] } @globalChecks);
my %profile = map { $_ => 1 } (qw(pattern hits), @damageKeys, @plannerKeys);

sub locate {
	my ($class, $pluginFolder) = @_;
	my $path = Settings::getControlFilename(FILE);
	return $path if defined $path;
	my ($controlFolder) = Settings::getControlFolders();
	my $destination = File::Spec->catfile($controlFolder || 'control', FILE);
	my $legacy = File::Spec->catfile($pluginFolder, FILE);
	if (-f $legacy) {
		warning "[smarterSafetyWall] Move $legacy to $destination to migrate your settings.\n", 'info';
		return $legacy;
	}
	my $sample = File::Spec->catfile($pluginFolder, SAMPLE);
	die "Copy $sample to $destination, then reload the plugin.\n";
}

sub load {
	my ($class, $path) = @_;
	my %settings;
	die "Cannot parse the settings file. Correct the reported syntax or file error.\n"
		unless eval { parseConfigFile($path, \%settings) };
	for (values %settings) { $_ = undef if defined $_ && $_ eq '' }
	_validateKeys(\%settings);
	_check(\%settings, @$_) for @globalChecks;

	my %options = (
		dist         => $settings{distance},
		expiryMargin => $settings{secondsBeforeExpiry},
		spareHits    => $settings{spareHits},
		wallHug      => $settings{wallHug},
		recovery     => $settings{recovery},
	);
	my $default = SafetyWall::Planner->new(%options, pattern => $settings{pattern});
	my %monsters;
	for (my $i = 0; exists $settings{"monster_$i"}; $i++) {
		my $id = $settings{"monster_$i"};
		die 'monster block ' . ($i + 1) . " requires a positive numeric ID\n" unless defined $id && $id =~ /\A[1-9][0-9]*\z/;
		die "monster $id appears more than once\n" if exists $monsters{$id};
		my $pattern = $settings{"monster_${i}_pattern"};
		my $hits = $settings{"monster_${i}_hits"};
		die "monster $id: hits must be a positive integer\n" if defined $hits && $hits !~ /^[1-9][0-9]*$/;
		for my $key (@damageKeys) {
			my $value = $settings{"monster_${i}_$key"};
			die "monster $id: $key must be a non-negative integer\n" if defined $value && $value !~ /\A[0-9]+\z/;
		}

		my %overrides = map { $_ => $settings{"monster_${i}_$_"} } @plannerKeys;
		my $planner = $default;
		if (grep { defined } ($pattern, values %overrides)) {
			$overrides{recovery} //= $settings{recovery};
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
	my %skillLocks;
	for (my $i = 0; exists $settings{"skillLock_$i"}; $i++) {
		my $skill = $settings{"skillLock_$i"};
		my $seconds = $settings{"skillLock_${i}_seconds"};
		die "unknown skillLock skill '" . ($skill // '(missing)') . "'\n"
			unless defined $skill && defined Skill::lookupIDNByHandle($skill);
		die "skillLock $skill: seconds must be a positive number\n"
			unless defined $seconds && $seconds =~ /\A(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)\z/ && $seconds > 0;
		die "skillLock $skill appears more than once\n" if exists $skillLocks{$skill};
		$skillLocks{$skill} = 0 + $seconds;
	}
	my $guard = _skillList($settings{guard} // 'WZ_WATERBALL', 'guard');
	my $bypass = _skillList($settings{bypassSkills} // 'MG_COLDBOLT, MG_FIREBOLT, MG_LIGHTNINGBOLT', 'bypassSkills');
	return {
		planner   => $default,
		monsters  => \%monsters,
		guard     => { map { $_ => 1 } keys %$guard },
		bypassSkills => { map { $_ => 1 } values %$bypass },
		skillLocks => \%skillLocks,
		level     => $settings{level},
		waterOnly => defined $settings{footing},
		withoutGemstone => ($settings{gemstone} || '') eq 'none',
	};
}

sub _skillList {
	my ($value, $label) = @_;
	return {} if $value eq 'none';
	$value =~ s/,\s*\z// if $value =~ /[^,\s]/;
	my %skills;
	for my $skill (split /,/, $value, -1) {
		$skill =~ s/^\s+|\s+$//g;
		my $id = Skill::lookupIDNByHandle($skill);
		die "unknown $label skill '$skill'; use a skill handle from OpenKore's tables\n" unless defined $id;
		$skills{$skill} = $id;
	}
	return \%skills;
}

sub _validateKeys {
	my ($settings) = @_;
	for my $key (sort keys %$settings) {
		next if $global{$key} || $key =~ /\Amonster_[0-9]+\z/;
		next if $key =~ /\AskillLock_[0-9]+\z/;
		next if $key =~ /\A(skillLock_[0-9]+)_seconds\z/ && exists $settings->{$1};
		if ($key =~ /\A(monster_[0-9]+)_(.+)\z/ && exists $settings->{$1}) {
			next if $profile{$2};
			my $id = $settings->{$1} // '(missing ID)';
			die "monster $id: unknown setting '$2'\n";
		}
		die "unknown setting '$key'\n";
	}
}

sub _check {
	my ($settings, $key, $syntax, $expected) = @_;
	my $value = $settings->{$key};
	die "$key must be $expected\n" if defined $value && $value !~ $syntax;
	return;
}

1;
