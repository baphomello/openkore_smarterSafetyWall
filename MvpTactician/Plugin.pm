package MvpTactician::Plugin;

use strict;
use warnings;

use Commands;
use Log qw(message error);

sub new {
	my ($class, %args) = @_;
	return bless {
		name       => $args{name},
		version    => $args{version},
		commandIds => undef,
	}, $class;
}

sub load {
	my ($self) = @_;
	$self->{commandIds} = Commands::register([
		'mvpt',
		[
			'MVP tactician: safe casting tactics for Wizard classes.',
			['status', 'Show the plugin version and current mode.'],
		],
		sub { $self->_onCommand(@_) },
	]);
	return;
}

sub unload {
	my ($self) = @_;
	Commands::unregister($self->{commandIds}) if $self->{commandIds};
	$self->{commandIds} = undef;
	return;
}

sub _onCommand {
	my ($self, undef, $args) = @_;
	my ($subcommand) = split ' ', (defined $args ? $args : '');

	if (!defined $subcommand || $subcommand eq 'status') {
		message sprintf("[%s] version %s, mode: idle (no tactics yet)\n", $self->{name}, $self->{version}), 'info';
		return;
	}

	error sprintf("[%s] Unknown subcommand '%s'. Usage: mvpt status\n", $self->{name}, $subcommand);
	return;
}

1;
