package SafetyWall::Kore::Ground;

use strict;
use warnings;

use Globals qw($accountID %spells);

use constant SAFETY_WALL_UNIT => 126;
use constant PNEUMA_UNIT => 133;
use constant REJECTION_SECONDS => 10;

sub new { return bless { rejected => {}, dry => {} }, $_[0] }

sub blocked {
	my ($self, $now) = @_;
	my $rejected = $self->{rejected};
	delete @$rejected{grep { $rejected->{$_} <= $now } keys %$rejected};
	my %taken = %$rejected;
	for my $unit (values %spells) {
		my $type = $unit->{type};
		next unless defined $type && ($type == SAFETY_WALL_UNIT || $type == PNEUMA_UNIT);
		my ($x, $y) = @{ $unit->{pos} }{qw(x y)};
		# Pneuma's center packet represents the server's 3 x 3 layout.
		my $radius = $type == PNEUMA_UNIT ? 1 : 0;
		for my $dx (-$radius .. $radius) {
			$taken{($x + $dx) . ',' . ($y + $_)} = 1 for -$radius .. $radius;
		}
	}
	return sub { $taken{join(',', @_)} };
}

sub foreignWallAt {
	my ($self, $cell) = @_;
	my $foreign = 0;
	for my $unit (values %spells) {
		next unless defined $unit->{type} && $unit->{type} == SAFETY_WALL_UNIT;
		next if defined $unit->{isVisible} && !$unit->{isVisible};
		my $owner = $unit->{sourceID};
		my $pos = $unit->{pos};
		next unless $owner && $pos && $pos->{x} == $cell->{x} && $pos->{y} == $cell->{y};
		return 0 if $owner eq $accountID;
		$foreign = 1;
	}
	return $foreign;
}

sub reject {
	my ($self, $cell, $now) = @_;
	$self->{rejected}{"$cell->{x},$cell->{y}"} = $now + REJECTION_SECONDS;
	return;
}

sub clearRejected { %{ $_[0]{rejected} } = (); return }

sub dryAt {
	my ($self, $map, $x, $y) = @_;
	return $self->{dry}{$map}{"$x,$y"};
}

sub markDry {
	my ($self, $field, $cell) = @_;
	my ($x, $y) = @$cell{qw(x y)};
	return unless $field->isWater($x, $y);
	my $dry = $self->{dry}{ $field->baseName };
	return if $dry && $dry->{"$x,$y"};
	$self->{dry}{ $field->baseName }{"$x,$y"} = 1;
	return $cell;
}

1;
