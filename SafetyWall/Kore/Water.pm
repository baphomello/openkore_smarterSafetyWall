package SafetyWall::Kore::Water;

use strict;
use warnings;

use Globals qw($accountID $char $field);

use constant SKILL_ID => 86;
use constant FAILURE_WINDOW => 10;
use constant RETRY_SECONDS => 15;
use constant FAILURE_THRESHOLD => 3;

sub new { return bless { failures => {} }, $_[0] }

sub preference {
	my ($self, $now) = @_;
	my $map = $field->baseName;
	return sub { $field->isWater(@_) && !$self->_suspect($map, @_, $now) };
}

sub footing { return sub { $field->isWater(@_) } }

sub concerned {
	my ($self, $cell, $now) = @_;
	return $self->_suspect($field->baseName, @$cell{qw(x y)}, $now);
}

sub failed {
	my ($self, $skillID, $cause, $now) = @_;
	return unless $char && $field && defined $cause && $cause == 0
		&& defined $skillID && $skillID == SKILL_ID;
	my $cell = $char->position or return;
	my ($x, $y) = @$cell{qw(x y)};
	return unless $field->isWater($x, $y);
	my $entry = $self->{failures}{ $field->baseName }{"$x,$y"} ||= {};
	if (!$entry->{count} || $now - $entry->{first} > FAILURE_WINDOW) {
		$entry->{count} = 0;
		$entry->{first} = $now;
	}
	return if ++$entry->{count} < FAILURE_THRESHOLD;
	$entry->{count} = 0;
	$entry->{until} = $now + RETRY_SECONDS;
	return $cell;
}

sub success {
	my ($self, $packet) = @_;
	return unless ($packet->{sourceID} || '') eq $accountID && ($packet->{skillID} || 0) == SKILL_ID;
	my $cell = $char->position or return;
	delete $self->{failures}{ $field->baseName }{join(',', @$cell{qw(x y)})};
	return;
}

sub clear { %{ $_[0]{failures} } = (); return }

sub _suspect {
	my ($self, $map, $x, $y, $now) = @_;
	my $entry = $self->{failures}{$map}{"$x,$y"} or return 0;
	return ($entry->{until} || 0) > $now ? 1 : 0;
}

1;
