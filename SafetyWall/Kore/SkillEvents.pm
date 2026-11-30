package SafetyWall::Kore::SkillEvents;

use strict;
use warnings;

use Exporter 'import';
use Time::HiRes qw(time);
use Log qw(message);

our @EXPORT_OK = qw(skillHooks);

sub skillHooks {
	my ($kore, $name, $onDamage, $onWallFailure) = @_;
	my $casts = $kore->castLock;
	return (
		['packet/skill_cast', sub { $casts->started($_[1], time) }],
		['packet_skilluse', sub { $casts->finished($_[1]) }],
		['packet/skill_use', sub {
			my $packet = $_[1];
			$kore->noteSkillDamage($packet);
			$onDamage->(@$packet{qw(sourceID targetID damage)}, 1);
		}],
		['packet_skillfail', sub {
			my ($id, $cause) = @{ $_[1] }{qw(skillID cause)};
			$casts->failed($id);
			return $onWallFailure->() if $kore->isWallSkill($id);
			my $cell = $kore->noteSkillFailed($id, $cause) or return;
			message sprintf("[%s] (%d, %d) is not water for the server; walls avoid it now\n", $name, $cell->{x}, $cell->{y}), 'info';
		}],
		['packet_castCancelled', sub {
			my $id = $casts->cancelled($_[1]);
			$onWallFailure->() if $kore->isWallSkill($id);
		}],
	);
}

1;
