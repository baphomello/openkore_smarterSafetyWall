package SafetyWall::Kore::SkillEvents;

use strict;
use warnings;

use Exporter 'import';
use Time::HiRes qw(time);
use Log qw(message);
use Skill ();

our @EXPORT_OK = qw(skillHooks);

use constant BASIC_FAILURE => 0;
use constant POSITION_FAILURE => 26;

sub skillHooks {
	my ($kore, $name, $onDamage, $onWallFailure, $onAbort, $onComplete, $onWallCast) = @_;
	my $casts = $kore->castLock;
	my $discard = sub {
		my ($id) = @_;
		return unless $id;
		my $skill = Skill->new(idn => $id)->getHandle;
		$onAbort->($skill) if defined $skill;
	};
	return (
		['packet/skill_cast', sub {
			my $packet = $_[1];
			return if $packet->{return};
			my $now = time;
			my $ownCast = $casts->started($packet, $now);
			$onWallCast->($packet, $now) if $ownCast && $kore->isWallSkill($packet->{skillID});
			$kore->noteVolleyCast($packet, ($packet->{wait} || 0) / 1000);
		}],
		['packet_skilluse', sub {
			my $packet = $_[1];
			$kore->water->success($packet) if $kore->inGame;
			my $now = time;
			my $completed = $casts->finished($packet, $now) or return;
			$kore->noteVolleyCast($packet, 0);
			$onComplete->(@$completed{qw(skill seconds)}, $now);
		}],
		['packet/skill_use', sub {
			my $packet = $_[1];
			return if $packet->{return};
			$kore->noteSkillDamage($packet);
			$onDamage->(@$packet{qw(sourceID targetID damage)}, 1, 0, $packet->{skillID});
		}],
		['packet_skillfail', sub {
			my ($id, $cause) = @{ $_[1] }{qw(skillID cause)};
			$casts->failed($id);
			$discard->($id);
			$kore->resetVolley if defined $id && $id == SafetyWall::Kore::WATER_BALL_SKILL();
			return $onWallFailure->(defined $cause && ($cause == BASIC_FAILURE || $cause == POSITION_FAILURE))
				if $kore->isWallSkill($id);
			my $cell = $kore->water->failed($id, $cause, time) or return;
			message sprintf("[%s] Repeated Water Ball failures near (%d, %d); temporarily preferring other water cells\n", $name, $cell->{x}, $cell->{y}), 'info';
		}],
		['packet_castCancelled', sub {
			my $id = $casts->cancelled($_[1]);
			$discard->($id);
			$kore->resetVolley if defined $id && $id == SafetyWall::Kore::WATER_BALL_SKILL();
			$onWallFailure->() if $kore->isWallSkill($id);
		}],
	);
}

1;
