use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

sub encounter {
	my $boss = startEncounter(@_);
	my $egg = bless { ID => 'egg', nameID => 1048, x => 7, y => 19 }, 'SafetyWallTest::Actor';
	push @$Globals::monstersList, $egg;
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'smarterSafetyWall.txt');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	return ($boss, $egg);
}

sub candidates {
	my ($actor, @ids) = @_;
	hook('getBestTarget', { actor => $actor, possibleTargets => \@ids });
	return \@ids;
}

subtest 'OpenKore reselects after the route toward a distant egg is vetoed' => sub {
	my ($boss, $egg) = encounter();
	my $route = { attackID => 'egg', dest => { pos => { x => 5, y => 10 } } };
	is_deeply(candidates($Globals::char, qw(egg boss)), [qw(egg boss)], 'selection is unchanged before the veto');
	@Globals::ai_seq = qw(route attack follow);
	@Globals::ai_seq_args = ($route, { ID => 'egg' }, { ID => 'party' });
	ok(hook('route_before_move', { args => $route, return => 0 }), 'the route cannot leave the current wall');
	hook('AI_start');
	is_deeply(\@Globals::ai_seq, ['follow'], 'the blocked attack and its route yield to normal target selection');
	is_deeply(candidates($Globals::char, qw(egg boss)), ['boss'], 'the target at reach remains available');
	is_deeply(candidates($egg, qw(egg boss)), [qw(egg boss)], 'other actors keep their own candidates');
	$egg->{y} = 18;
	is_deeply(candidates($Globals::char, qw(egg boss)), [qw(egg boss)], 'a moved target can be chosen again');
	done_testing;
};

subtest 'the short route can resume from a wall confirmed at the meeting cell' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	encounter();
	my $route = { attackID => 'egg', dest => { pos => { x => 5, y => 10 } } };
	@Globals::ai_seq = qw(route attack);
	@Globals::ai_seq_args = ($route, { ID => 'egg' });
	$now = 101;
	hook('AI_start');
	is(AI::action(), '', 'the current wall has not reached half of its lifetime');
	is_deeply(candidates($Globals::char, qw(egg boss)), ['boss'], 'the nearby target can be attacked while waiting');

	$now = 125;
	hook('AI_start');
	is_deeply(AI::args(), { skillHandle => 'MG_SAFETYWALL', level => 10, x => 5, y => 10 },
		'the replacement is cast on the cell OpenKore chose');
	AI::dequeue();
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'a request alone does not authorize movement');

	$Globals::spells{replacement} = { ID => 'replacement', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 10 }, lvl => 10 };
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'the server-confirmed wall authorizes the step');
	is_deeply(AI::args(), { x => 5, y => 10 }, 'the step lands on the confirmed wall');
	is_deeply(candidates($Globals::char, qw(egg boss)), ['boss'], 'selection still waits for arrival');

	AI::dequeue();
	$Globals::char->{y} = 10;
	$now += .2;
	hook('AI_start');
	is_deeply(candidates($Globals::char, qw(egg boss)), [qw(egg boss)], 'the egg is eligible again from the new wall');
	done_testing;
};

subtest 'OpenKore can pursue the same egg when protection becomes unavailable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	encounter(char => { gems => 0 });
	my $route = { attackID => 'egg', dest => { pos => { x => 5, y => 10 } } };
	@Globals::ai_seq = qw(route attack);
	@Globals::ai_seq_args = ($route, { ID => 'egg' });
	hook('AI_start');
	is_deeply(candidates($Globals::char, qw(egg boss)), ['boss'], 'an existing wall can hold the approach');

	delete $Globals::spells{wall};
	$now += .2;
	hook('AI_start');
	is_deeply(candidates($Globals::char, qw(egg boss)), [qw(egg boss)], 'the same target is available without protection');
	ok(!hook('route_before_move', { args => $route, return => 0 }), 'OpenKore can use the original route');
	done_testing;
};

subtest 'a stationary hold keeps its cell when OpenKore wants to approach another target' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	encounter(settings => { pattern => 'hold' });
	@Globals::ai_seq = qw(route attack);
	@Globals::ai_seq_args = ({ attackID => 'egg', dest => { pos => { x => 5, y => 10 } } }, { ID => 'egg' });
	hook('AI_start');
	$now = 126;
	hook('AI_start');
	is(AI::action(), '', 'no cast or step leaves the configured stationary hold');
	is_deeply(candidates($Globals::char, qw(egg boss)), ['boss'], 'OpenKore can attack the nearby target');
	done_testing;
};

done_testing;
