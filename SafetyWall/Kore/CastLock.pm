package SafetyWall::Kore::CastLock;

use strict;
use warnings;

use Globals qw($accountID $char);
use Skill;

use constant MIN_ATTACK_MOTION => 100;
use constant CAST_RESULT_GRACE => 0.5;

sub new { return bless {}, $_[0] }

sub started {
	my ($self, $packet, $now) = @_;
	return unless ($packet->{sourceID} || '') eq $accountID;
	my $id = $packet->{skillID} or return;
	my $skill = Skill->new(idn => $id);
	my $motion = $char && $char->{attack_delay};
	my $wait = ($packet->{wait} || 0) / 1000;
	$self->{cast} = {
		id => $id, skill => $skill->getHandle, target => _target($packet),
		startedAt => $now,
		castUntil => $now + $wait + ($wait ? CAST_RESULT_GRACE : 0),
		motionUntil => $motion ? $now + ($motion + MIN_ATTACK_MOTION) / 1000 : $now,
	};
	return 1;
}

sub finished {
	my ($self, $packet, $now) = @_;
	return unless ($packet->{sourceID} || '') eq $accountID;
	my $cast = $self->{cast} or return;
	return unless $packet->{skillID} && $packet->{skillID} == $cast->{id} && $cast->{target} eq _target($packet);
	return unless defined delete $cast->{castUntil};
	return { skill => $cast->{skill}, seconds => $now - $cast->{startedAt} };
}

sub failed {
	my ($self, $id) = @_;
	my $cast = $self->{cast} or return;
	$self->reset if defined $id && $cast->{id} == $id;
	return;
}

sub cancelled {
	my ($self, $packet) = @_;
	return unless ($packet->{sourceID} || '') eq $accountID;
	my $cast = $self->{cast} or return;
	return unless defined $cast->{castUntil};
	$self->reset;
	return $cast->{id};
}

sub activeSkill {
	my ($self, $now, $actorCast) = @_;
	my $cast = $self->{cast};
	if ($cast) {
		return $cast->{skill} if $now < ($cast->{castUntil} || 0) || $now < $cast->{motionUntil};
		return;
	}
	# A reload can begin after the server has already announced the cast.
	return unless $actorCast && $actorCast->{skill};
	return $actorCast->{skill}->getHandle;
}

sub reset { delete $_[0]{cast}; return }

sub _target {
	my $target = $_[0]{targetID} || '';
	return $target eq "\0" x 4 ? '' : $target;
}

1;
