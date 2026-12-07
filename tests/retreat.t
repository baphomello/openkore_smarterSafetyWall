use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";
use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Plugin;

sub acknowledge {
	my ($x, $y) = @_;
	$Globals::char->{pos_to} = { x => $x, y => $y };
	hook('packet/character_moves', {});
}

subtest 'OpenKore can retreat and the plugin protects the new position' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', recovery => 'return' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	my $route = { runFromTarget => 1, next_pos => { x => 5, y => 11 }, dest => { pos => { x => 5, y => 11 } } };
	@Globals::ai_seq = qw(route attack);
	@Globals::ai_seq_args = ($route, { ID => 'boss' });
	ok(!hook('route_before_move', { args => $route, return => 0 }), 'the defensive route is not vetoed');
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'route', 'the retreat remains in the OpenKore queue');
	acknowledge(5, 11);
	AI::dequeue();
	$Globals::char->{y} = 11;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'skill_use', 'protection is requested after the retreat');
	is_deeply({ map { $_ => (AI::args() || {})->{$_} } qw(x y) }, { x => 5, y => 11 },
		'the plugin protects the new position instead of returning to the old wall');
	done_testing;
};

subtest 'a retreat is not undone when a new wall is unavailable' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', recovery => 'return' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	my $route = { runFromTarget => 1, next_pos => { x => 5, y => 11 }, dest => { pos => { x => 5, y => 11 } } };
	hook('route_before_move', { args => $route, return => 0 });
	acknowledge(5, 11);
	$Globals::char->{y} = 11;
	$Globals::char->{gems} = 0;
	$now += .2;
	hook('AI_start');
	is(AI::action(), '', 'OpenKore keeps control instead of returning to the old wall');
	ok(hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 }),
		'combat is not blocked when protection is unavailable');
	done_testing;
};

subtest 'an unconfirmed retreat does not override knockback recovery' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', recovery => 'return' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	my $route = { runFromTarget => 1, next_pos => { x => 5, y => 11 } };
	hook('route_before_move', { args => $route, return => 0 });
	$Globals::char->{x} = 4;
	hook('packet/actor_movement_interrupted', { ID => 'char', x => 4, y => 9 });
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'an unacknowledged route does not change the recovery policy');
	is_deeply(AI::args(), { x => 5, y => 9 }, 'the configured policy returns to the existing wall');
	done_testing;
};

subtest 'a different movement acknowledgement does not confirm a retreat' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { pattern => 'around', recovery => 'return' });
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	$Globals::spells{wall} = { ID => 'wall', sourceID => 'char', type => 0x7e,
		pos => { x => 5, y => 9 }, lvl => 10 };
	hook('AI_start');
	hook('route_before_move', { args => { runFromTarget => 1, next_pos => { x => 5, y => 11 } }, return => 0 });
	acknowledge(4, 9);
	$Globals::char->{x} = 4;
	$now += .2;
	hook('AI_start');
	is(AI::action(), 'move', 'a movement to another destination is not the retreat');
	is_deeply(AI::args(), { x => 5, y => 9 }, 'the configured recovery remains active');
	done_testing;
};

done_testing;
