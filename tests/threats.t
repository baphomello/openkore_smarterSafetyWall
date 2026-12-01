use strict;
use warnings;

use FindBin;
use lib "$FindBin::Bin/..", "$FindBin::Bin/lib";

use Test::More;
use SafetyWallTest::OpenKore qw(startEncounter hook messages);
use SafetyWall::Plugin;

sub beginEncounter {
	my $monster = startEncounter(@_);
	my $plugin = SafetyWall::Plugin->new(name => 'smarterSafetyWall', settingsFile => 'smarterSafetyWall.txt');
	$plugin->load;
	return $monster;
}

sub attackAllowed {
	return hook('checkSelfCondition', { prefix => 'attackSkillSlot_0', return => 1 });
}

sub routeAllowed {
	return !hook('route_before_move', { args => { attackID => 'boss' }, return => 0 });
}

subtest 'a closer idle listed monster does not displace the active threat' => sub {
	beginEncounter(settings => { distance => 6, monster_1 => 3976 }, monster => { x => 11 });
	push @$Globals::monstersList, bless { ID => 'idle', nameID => 3976, x => 6, y => 9 }, 'SafetyWallTest::Actor';
	ok(!attackAllowed(), 'the attack waits for protection against the boss six cells away');
	ok(!routeAllowed(), 'the attack route also waits');
	done_testing;
};

subtest 'hold retains its cells through brief loss of the same actor' => sub {
	my $now = 100;
	no warnings 'redefine';
	local *SafetyWall::Plugin::time = sub { $now };
	my $boss = beginEncounter(
		settings => { pattern => 'hold', monster_0_wallDistance => 1, monster_1 => 3976 },
		char => { x => 1, y => 7, gems => 0 }, monster => { x => 3, y => 7 },
	);
	my $selections = sub { scalar grep { /hold strip/ } messages() };
	hook('AI_start');
	is($selections->(), 1, 'the strip is established');
	@$Globals::monstersList = (bless { ID => 'idle', nameID => 3976, x => 3, y => 8 }, 'SafetyWallTest::Actor');
	$now += .2;
	hook('AI_start');
	ok(attackAllowed(), 'an invisible target does not block combat');
	@$Globals::monstersList = ($boss);
	$now += .2;
	hook('AI_start');
	is($selections->(), 1, 'the boss resumes on the same strip');
	@$Globals::monstersList = ();
	$now += 3;
	hook('AI_start');
	@$Globals::monstersList = ($boss);
	$now += .2;
	hook('AI_start');
	is($selections->(), 2, 'a long loss expires the strip');
	hook('Network::Receive::map_changed');
	$now += .2;
	hook('AI_start');
	is($selections->(), 3, 'a map change always clears the strip');
	$Globals::char->{dead} = 1;
	$now += .2;
	hook('AI_start');
	$Globals::char->{dead} = 0;
	$now += .2;
	hook('AI_start');
	is($selections->(), 4, 'death always clears the strip');
	done_testing;
};

done_testing;
