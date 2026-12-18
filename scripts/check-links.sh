#!/usr/bin/env bash
# Checks every relative link and #anchor in the markdown under a folder, the repository by default. Prints each broken
# one with its file and line, and exits 1 when there's one. Web links and code are skipped.
#
# usage: scripts/check-links.sh [folder]
set -euo pipefail

[[ $# -le 1 ]] || { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
root=$(cd "${1:-$(dirname "$0")/..}" && pwd)

perl -CSD -Mutf8 - "$root" <<'PERL'
use strict;
use warnings;
use File::Find;
use File::Basename qw(dirname);
use File::Spec;

my $root = shift;
my @files;
find({
    wanted => sub { push @files, $File::Find::name if -f && /\.md\z/ },
    preprocess => sub { grep { !/\A(\.git|\.build|DerivedData|node_modules)\z/ } @_ },
}, $root);

sub lines_outside_code {
    my ($path) = @_;
    open my $fh, '<', $path or return ();
    my ($fence, @lines) = (undef);
    while (my $line = <$fh>) {
        if ($line =~ /\A\s*(`{3,}|~{3,})/) {
            if (!defined $fence) { $fence = substr($1, 0, 1) } elsif (substr($1, 0, 1) eq $fence) { undef $fence }
            push @lines, '';
            next;
        }
        push @lines, defined $fence ? '' : $line =~ s/`+[^`]*`+//gr;
    }
    return @lines;
}

# GitHub's anchors: lowercased, punctuation dropped, spaces as hyphens, repeats numbered.
my %anchors;
sub anchors_of {
    my ($path) = @_;
    return $anchors{$path} //= do {
        my (%seen, %set);
        open my $fh, '<', $path or die;
        my $fence;
        while (my $line = <$fh>) {
            if ($line =~ /\A\s*(`{3,}|~{3,})/) {
                if (!defined $fence) { $fence = substr($1, 0, 1) } elsif (substr($1, 0, 1) eq $fence) { undef $fence }
                next;
            }
            next if defined $fence;
            $set{lc $1} = 1 while $line =~ /<a\s+(?:name|id)="([^"]+)"/g;
            next unless $line =~ /\A#{1,6}\s+(.*?)\s*#*\s*\z/;
            my $slug = lc $1;
            $slug =~ s/\[([^\]]*)\]\([^)]*\)/$1/g;
            $slug =~ s/[^\w\- ]//g;
            $slug =~ s/ /-/g;
            my $n = $seen{$slug}++;
            $set{$n ? "$slug-$n" : $slug} = 1;
        }
        \%set;
    };
}

my $broken = 0;
for my $file (sort @files) {
    my $name = File::Spec->abs2rel($file, $root);
    my @lines = lines_outside_code($file);
    for my $i (0 .. $#lines) {
        my @targets;
        push @targets, $1 while $lines[$i] =~ /\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)/g;
        push @targets, $1 if $lines[$i] =~ /\A\s*\[[^\]]+\]:\s*<?(\S+?)>?(?:\s|\z)/;
        for my $target (@targets) {
            next if $target =~ /\A[a-z][a-z0-9+.-]*:/i;
            my ($path, $anchor) = split /#/, $target, 2;
            my $resolved = $path eq '' ? $file
                : $path =~ m{\A/} ? "$root$path"
                : File::Spec->catfile(dirname($file), $path);
            if ($path ne '' && !-e $resolved) {
                print STDERR "$name:", $i + 1, ": $path doesn't exist\n";
                $broken++;
                next;
            }
            next unless defined $anchor && $anchor ne '' && -f $resolved && $resolved =~ /\.md\z/;
            next if anchors_of($resolved)->{lc $anchor};
            my $in = File::Spec->abs2rel(File::Spec->rel2abs($resolved), $root);
            $in =~ s{(?:[^/]+/\.\./)+}{}g;
            print STDERR "$name:", $i + 1, ": #$anchor isn't a heading in $in\n";
            $broken++;
        }
    }
}
exit($broken ? 1 : 0);
PERL
