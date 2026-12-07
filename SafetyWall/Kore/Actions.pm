package SafetyWall::Kore::Actions;

use strict;
use warnings;

use AI ();
use Exporter 'import';
use Globals qw($char);
use Scalar::Util qw(refaddr);
use Utils ();

our @EXPORT_OK = qw(busy walkQueued castWall move);

sub busy {
	my ($self, $lockingSkill) = @_;
	return 1 if (@_ > 1 ? $lockingSkill : $self->lockingSkill) || $self->postDelay;
	my $action = AI::action() // '';
	return 1 if $action eq 'skill_use' && (AI::args() || {})->{skill_used};
	for my $i (0 .. $#Globals::ai_seq) {
		return 1 if $Globals::ai_seq[$i] eq 'skill_use' && ($Globals::ai_seq_args[$i]{skillHandle} || '') eq 'MG_SAFETYWALL';
	}
	return 1 if $action eq 'move' || $action eq 'route';
	return 1 unless Utils::actorFinishedMovement($char);
	return 0;
}

sub walkQueued {
	return scalar grep { $_ eq 'move' || $_ eq 'route' } @Globals::ai_seq;
}

sub castWall {
	my ($self, $level, $cell) = @_;
	my $previous = $Globals::ai_seq_args[0];
	AI::ai_skillUse('MG_SAFETYWALL', $level, 0, 0, $cell->{x}, $cell->{y});
	my $queued = $Globals::ai_seq_args[0];
	return 0 unless (AI::action() // '') eq 'skill_use' && $queued
		&& ($queued->{skillHandle} // '') eq 'MG_SAFETYWALL'
		&& defined $queued->{x} && defined $queued->{y}
		&& $queued->{x} == $cell->{x} && $queued->{y} == $cell->{y};
	return !$previous || refaddr($previous) != refaddr($queued) ? 1 : 0;
}

sub move {
	my ($self, $cell) = @_;
	$char->move($cell->{x}, $cell->{y});
	return;
}

1;
