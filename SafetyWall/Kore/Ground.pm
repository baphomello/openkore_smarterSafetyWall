package SafetyWall::Kore::Ground;

use strict;
use warnings;

use Globals qw($accountID %spells);

use constant SAFETY_WALL_UNIT => 126;
use constant PNEUMA_UNIT => 133;
use constant LAND_PROTECTOR_UNIT => 157;
use constant REJECTION_SECONDS => 10;

sub new { return bless { rejected => {}, dry => {} }, $_[0] }

sub ownWalls {
	return [map { { id => $_->{ID}, %{ $_->{pos} }, level => $_->{lvl} } }
		grep { ($_->{type} // 0) == SAFETY_WALL_UNIT && ($_->{sourceID} // '') eq $accountID && $_->{pos} }
		values %spells];
}

sub inspect {
	my ($self, $cell, $now) = @_;
	my $rejected = $self->{rejected};
	delete @$rejected{grep { $rejected->{$_} <= $now } keys %$rejected};
	my %taken = %$rejected;
	my %landProtector;
	my ($ownWall, $visibleOwnWall, $foreignWall);
	for my $unit (values %spells) {
		my $type = $unit->{type};
		next unless defined $type && ($type == SAFETY_WALL_UNIT || $type == PNEUMA_UNIT || $type == LAND_PROTECTOR_UNIT);
		my $position = $unit->{pos} or next;
		my ($x, $y) = @$position{qw(x y)};
		next unless defined $x && defined $y;
		if ($type == LAND_PROTECTOR_UNIT) {
			$landProtector{"$x,$y"} = $taken{"$x,$y"} = 1;
			next;
		}
		if ($type == PNEUMA_UNIT) {
			# The packet carries only the center of Pneuma's 3 x 3 footprint.
			for my $dx (-1 .. 1) {
				$taken{($x + $dx) . ',' . ($y + $_)} = 1 for -1 .. 1;
			}
			next;
		}

		$taken{"$x,$y"} = 1;
		my $owner = $unit->{sourceID};
		next unless defined $owner && $x == $cell->{x} && $y == $cell->{y};
		my $mine = $owner eq $accountID;
		$ownWall = 1 if $mine;
		next if !$owner || (defined $unit->{isVisible} && !$unit->{isVisible});
		if ($mine) {
			$visibleOwnWall = 1;
		} else {
			$foreignWall = 1;
		}
	}
	return {
		blocked     => sub { $taken{join(',', @_)} },
		landProtected => sub { $landProtector{join(',', @_)} },
		ownWall     => $ownWall,
		foreignWall => $foreignWall && !$visibleOwnWall,
	};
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
