#!/usr/bin/perl
# Confirm a previous empty scan. Read only process names and child lists.
# Enable strict checking without loading strict.pm on every poll.
use v5.14;

my ($proc, $hosts, $leaves, $scanner, $seconds) = splice @ARGV, 0, 5;
# A successful check needs no subprocess. Only the full scanner can launch
# children, so give timeout the remaining budget when handing off to it.
alarm $seconds;
my %host = map { $_ => 1 } split / /, $hosts;
my %leaf = map { $_ => 1 } split / /, $leaves;
my %seen = map { $_ => 1 } @ARGV;
my $budget = 2048;
my $max_leaves = 16;  # IDLE_LEAF_LIMIT in agents.py, across all tasks of one terminal.
my $have_cwd = opendir my $cwd, '.';
full() unless $have_cwd;

sub full {
    # A failed task read can leave us in procfs. Start the scanner and
    # its children in the original directory, even for relative paths.
    if ($have_cwd) { chdir $cwd or exit 1 }
    my $left = alarm 0 or exit 1;
    exec 'timeout', '-k', '1', $left, 'python3', '-BIS', $scanner, @ARGV;
    exit 1;
}

sub name {
    my ($pid) = @_;
    # Each file needs one small sysread. Reuse one unbuffered handle.
    open READER, '<:unix', "$proc/$pid/comm" or full();
    my $n = sysread READER, my $comm, 64;
    full() unless $n && $n < 64 && chomp $comm;
    return $comm;
}

sub quiet {
    my ($pid, $remaining) = @_;
    # Resolve the task directory once, including for threaded renderers.
    # Check every thread, since any one of them may have started a job.
    opendir my $dir, "$proc/$pid/task" or full();
    chdir $dir or full();
    my $before = $budget;
    my $limit = 11 * $remaining + 1;
    my $children;
    my @shells;
    while (1) {
        $! = 0;
        my $tid = readdir $dir;
        last unless defined $tid;
        next if $tid eq '.' || $tid eq '..';
        full() unless $budget-- > 0;
        open READER, '<:unix', "$tid/children" or full();
        # Read beyond the longest valid list so a truncated prefix can't pass.
        my $n = sysread READER, $children, $limit;
        full() unless defined $n;
        next unless $n;
        full() unless $n <= 11 * $remaining && $children =~ /\A(?:[1-9][0-9]{0,9} )+\z/;
        for my $child (split / /, $children) {
            # No nested jobs, other window boundaries or repeated processes.
            full() if !$remaining-- || $child <= 1 || $seen{$child}++;
            push @shells, $child;
        }
    }
    full() if $! || $budget == $before;
    chdir $cwd or exit 1;
    for my $child (@shells) {
        full() unless $leaf{name($child)};
        quiet($child, 0);
    }
}

for my $pid (@ARGV) {
    last if $pid eq '--skip';
    next if $pid =~ /\A--(?:idle-hint|after=0|status-only|icons-only)\z/;
    full() unless $pid =~ /\A[0-9]{1,10}\z/ && $pid > 1;
    my $name = lc name($pid);
    $name =~ s/^\s+|\s+$//ag;
    quiet($pid, $max_leaves) if $host{$name};
}
print 'idle';
