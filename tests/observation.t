use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook);
use SafetyWall::Encounter;
use SafetyWall::Kore;
use SafetyWall::Plugin;
use SafetyWall::Settings;

sub observeWall {
	my ($id, $x, $y, %extra) = @_;
	$Globals::spells{$id} = { ID => $id, sourceID => 'char', type => 0x7e,
		pos => { x => $x, y => $y }, %extra };
}

sub loadPlugin {
	$SafetyWallTest::OpenKore::pluginCallbacks{reload}->() if $_[0];
	local $Plugins::current_plugin_folder = "$FindBin::Bin/..";
	do "$Plugins::current_plugin_folder/smarterSafetyWall.pl" or die $@ || $!;
}

subtest 'an announced slow wall remains pending until its cast finishes' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	my %cell = map { $_ => AI::args()->{$_} } qw(x y);
	hook('packet/skill_cast', { sourceID => 'char', targetID => "\0" x 4, skillID => 12,
		%cell, wait => 12000 });
	$now = 107;
	hook('AI_start');
	is($plugin->{encounter}->pendingAction($plugin->{encounter}->state($now), $now), 'wall',
		'the wall remains pending after the original estimated deadline');
	$now = 112;
	observeWall('slow', @cell{qw(x y)});
	hook('packet_skilluse', { sourceID => 'char', targetID => '', skillID => 12 });
	hook('AI_start');
	is($plugin->{encounter}->state($now)->{walls}[0]{level}, 10,
		'the confirmed wall retains its requested level when the packet omits it');
	done_testing;
};

subtest 'another actor cannot extend the requested wall deadline' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = local *SafetyWall::Kore::time =
		local *SafetyWall::Kore::SkillEvents::time = sub { $now };
	startEncounter();
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'fixture');
	$plugin->load;
	hook('AI_start');
	my %cell = map { $_ => AI::args()->{$_} } qw(x y);
	hook('packet/skill_cast', { sourceID => 'other', targetID => "\0" x 4, skillID => 12,
		%cell, wait => 12000 });
	$now = 106.1;
	ok(!$plugin->{encounter}->pendingAction($plugin->{encounter}->state($now), $now),
		'the original request expires without a matching server announcement');
	done_testing;
};

subtest 'a confirmed wall can inherit the level of its own request' => sub {
	startEncounter(settings => { level => 7 });
	my $encounter = SafetyWall::Encounter->new(SafetyWall::Kore->new, SafetyWall::Settings->load('fixture'));
	my $state = $encounter->state(100);
	my $action = $encounter->nextAction($state, 100);
	is($action->{level}, 7, 'the request uses the configured level');
	$encounter->actionRequested($action, $state, 100);

	observeWall('ours', $action->{x}, $action->{y});
	observeWall('unmatched', $action->{x} + 1, $action->{y});
	observeWall('party', $action->{x}, $action->{y}, sourceID => 'someone-else');
	$encounter->sync(101);
	my %levels = map { $_->{id} => $_->{level} } @{ $encounter->state(101)->{walls} };
	is_deeply(\%levels, { ours => 7, unmatched => 1 }, 'only the matching wall inherits the request level');
	ok(!$encounter->pendingAction($encounter->state(101), 101), 'the wall confirms the request');
	$encounter->sync(102);
	%levels = map { $_->{id} => $_->{level} } @{ $encounter->state(102)->{walls} };
	is($levels{ours}, 7, 'later observations keep the inferred level');
	$Globals::spells{ours}{lvl} = 8;
	$encounter->sync(103);
	%levels = map { $_->{id} => $_->{level} } @{ $encounter->state(103)->{walls} };
	is($levels{ours}, 8, 'an explicit server level takes precedence');
	done_testing;
};

subtest 'an expired request can no longer supply a wall level' => sub {
	startEncounter(settings => { level => 7 });
	my $encounter = SafetyWall::Encounter->new(SafetyWall::Kore->new, SafetyWall::Settings->load('fixture'));
	my $state = $encounter->state(100);
	my $action = $encounter->nextAction($state, 100);
	$encounter->actionRequested($action, $state, 100);
	observeWall('late', $action->{x}, $action->{y});
	$encounter->sync(110);
	is($encounter->state(110)->{walls}[0]{level}, 1, 'an unmatched observation uses the conservative fallback');
	done_testing;
};

subtest 'map changes discard incoming pressure and unfinished locks' => sub {
	startEncounter();
	my $encounter = SafetyWall::Encounter->new(SafetyWall::Kore->new, SafetyWall::Settings->load('fixture'));
	$encounter->sampleLock('WZ_STORMGUST', 95);
	$encounter->sampleLock('WZ_WATERBALL', 98);
	$encounter->recordAttack(99, 'boss', 0, 0, 0);
	$encounter->mapChanged;
	$encounter->sampleLock(undef, 100);
	is($encounter->state(100)->{attackRate}, 0, 'the new map starts without incoming pressure');
	is($encounter->lockSeconds('WZ_WATERBALL'), 4, 'the interrupted volley did not supply a lock sample');
	is($encounter->lockSeconds('WZ_STORMGUST'), 3, 'completed samples remain available after travel');
	done_testing;
};

subtest 'reloading settings preserves the age of a wall already observed' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	loadPlugin();
	observeWall('old', 5, 9, lvl => 10);
	hook('AI_start');
	is(AI::action(), '', 'the fresh wall is kept');
	$now += 46;
	observeWall('nearby', 5, 8, lvl => 10);
	loadPlugin(1);
	hook('AI_start');
	is(AI::action(), 'move', 'after reload the expiring wall is still replaced');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the step uses the confirmed replacement');
	done_testing;
};

subtest 'reloading settings keeps attacks already taken by a wall' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { monster_0_hits => 8 });
	loadPlugin();
	observeWall('old', 5, 9, lvl => 10);
	hook('AI_start');
	hook('packet_attack', { sourceID => 'boss', targetID => 'char', dmg => 0, type => 0 }) for 1 .. 6;
	$now += 6;
	observeWall('nearby', 5, 8, lvl => 10);
	loadPlugin(1);
	hook('AI_start');
	is(AI::action(), 'move', 'the attack budget still requires a step after reload');
	is_deeply(AI::args(), { x => 5, y => 8 }, 'the step uses the confirmed replacement');
	done_testing;
};

subtest 'Lucky Dodge leaves the wall budget available' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter(settings => { monster_0_hits => 8 });
	loadPlugin();
	observeWall('current', 5, 9, lvl => 10);
	hook('AI_start');
	my %attack = (sourceID => 'boss', targetID => 'char', dmg => 0);
	hook('packet_attack', { %attack, type => 11 }) for 1 .. 6;
	$now += 6;
	observeWall('nearby', 5, 8, lvl => 10);
	hook('AI_start');
	is(AI::action(), '', 'the wall is kept after identifiable Lucky Dodges');
	hook('packet_attack', { %attack, type => 0 }) for 1 .. 6;
	$now += 6;
	hook('AI_start');
	is(AI::action(), 'move', 'ordinary zero-damage packets can still exhaust the attack budget');
	done_testing;
};

subtest 'an invalid settings reload keeps the active protection and pending request' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	startEncounter();
	loadPlugin();
	hook('AI_start');
	is(AI::action(), 'skill_use', 'a wall was already requested');
	AI::dequeue();
	$SafetyWallTest::OpenKore::settings{disance} = -1;
	{
		local *SafetyWall::Plugin::error = sub { Log::message(@_) };
		loadPlugin(1);
	}
	like(join('', SafetyWallTest::OpenKore::messages()), qr/unknown setting 'disance'/, 'the error is reported');
	ok(!hook('checkSelfCondition', {prefix => 'attackSkillSlot_0', return => 1}), 'the pending wall and the previous policy survive');
	delete $SafetyWallTest::OpenKore::settings{disance};
	observeWall('received', 5, 9, lvl => 10);
	$now += 1;
	hook('AI_start');
	ok(hook('checkSelfCondition', {prefix => 'attackSkillSlot_0', return => 1}), 'the original protection can still be confirmed');
	done_testing;
};

done_testing;
