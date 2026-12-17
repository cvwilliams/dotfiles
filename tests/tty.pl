#!/usr/bin/perl
# tests/tty.pl -- type keys into a command running in a real terminal
#
#   perl tests/tty.pl <key>... -- <command> [args...]
#
# Runs the command under script(1), which gives it a terminal, and types each
# key into it. Instead of fixed pauses, it watches the screen: it starts once
# the command has drawn something and gone quiet, and after each key it waits
# until the screen has been quiet for a moment (the key has been dealt with)
# before typing the next. When the keys are done it waits for the command to
# finish. So a test takes as long as the command needs, not a guess.
#
# An empty key is a half-second pause, for a command that works for a while
# without drawing anything (a job running in the background, say).
#
# Settings, from the environment:
#   TTY_READY    text to wait for before the first key: pick's alternate
#                screen ($'\e[?1049h') makes sure it's ready for keys
#                (default: any output)
#   TTY_TIMEOUT  seconds before the command is stopped (default 20), so a
#                picker left waiting for keys fails its test instead of
#                hanging the suite
#   TTY_LOG      file to record the screen in (default: none)
#   TTY_QUIET    seconds of quiet that count as done (default 0.2, or 0.5
#                on CI, where machines are slower and busier)
#
# Uses only Perl's own modules, so it runs on any Mac.

use strict;
use warnings;
use IPC::Open2;
use IO::Select;
use POSIX ':sys_wait_h';
use Time::HiRes qw(time sleep);

my $split = 0;
$split++ while $split < @ARGV && $ARGV[$split] ne '--';
die "usage: tty.pl <key>... -- <command> [args...]\n" if $split >= $#ARGV;
my @keys = @ARGV[0 .. $split - 1];
my @cmd  = @ARGV[$split + 1 .. $#ARGV];

my $ready    = $ENV{TTY_READY} // '';
my $deadline = time + ($ENV{TTY_TIMEOUT} || 20);
my $log      = $ENV{TTY_LOG} || '/dev/null';
my $quiet    = $ENV{TTY_QUIET} || ($ENV{CI} ? 0.5 : 0.2);   # CI machines are slower

my $pid = open2(my $out, my $in, 'script', '-q', $log, @cmd);
binmode $out;
binmode $in;
$in->autoflush(1);
my $select = IO::Select->new($out);
my $screen = '';
my $done = 0;

# Read what the command draws, waiting up to $wait seconds for it. False when
# nothing came (or the command has finished).
sub read_screen {
  my ($wait) = @_;
  return 0 if $done;
  $wait = $deadline - time if $wait > $deadline - time;
  return 0 if $wait <= 0 || !$select->can_read($wait);
  my $got = sysread($out, my $buf, 65536);
  if (!$got) { $done = 1; return 0 }
  $screen .= $buf;
  $screen = substr($screen, -8192) if length($screen) > 16384;
  return 1;
}

# Wait until the screen has been quiet for a moment
sub settle {
  while (!$done && time < $deadline) { last unless read_screen($quiet) }
}

# Ready: something drawn (the text asked for, if any), then quiet
until ($done || time >= $deadline || (length($screen) && index($screen, $ready) >= 0)) {
  read_screen(0.1);
}
settle();

for my $key (@keys) {
  last if $done || time >= $deadline;
  if ($key eq '') {
    my $until = time + 0.5;
    read_screen($until - time) while !$done && time < $until;
    next;
  }
  syswrite($in, $key);
  settle();
}

# Let the command finish; stop it at the deadline
read_screen(0.5) until $done || time >= $deadline;
close $in;
if (!$done) {
  kill 'TERM', $pid;
  sleep 0.2;
  kill 'KILL', $pid if waitpid($pid, WNOHANG) == 0;
}
waitpid($pid, 0);
exit 0;
