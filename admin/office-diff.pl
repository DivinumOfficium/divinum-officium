#!/usr/bin/perl
#
# office-diff.pl - compare two snapshots made by office-snapshot.pl and report
# what changed, grouping identical changes together.
#
# Each page is reduced to its text, one line per verse or paragraph, and the
# two versions of each page are diffed. Every change (a run of removed and
# added lines) is labelled with where it occurs: the Hour, the section heading
# and the column (1 = Latin, 2 = the second language). Identical changes on
# different pages are reported once, with the list of pages, so a change that
# affects a whole season shows up as one group instead of hundreds of diffs.
#
# Each group is also checked with the cosmetic filters (by default accents,
# case, punctuation, spacing and Unicode normalization): a group whose old
# and new text become the same under them is tagged "cosmetic". Groups are listed with substantive
# ones first, most widespread first.
#
# New warnings or errors from the scripts (the .err files) are reported first
# of all.
#
# Exit status: 0 if the snapshots match, 1 if they differ, 2 on error.
#
use strict;
use warnings;
use utf8;
use Getopt::Long;
use Algorithm::Diff;
use File::Find;
use File::Temp qw(tempdir);
use Storable qw(nstore retrieve);
use Unicode::Normalize qw(NFC NFD);

my $USAGE = <<'USAGE';
Usage: perl admin/office-diff.pl [option..] BEFORE AFTER

Compare two snapshots made by admin/office-snapshot.pl.

Options:
--ignore=LIST     differences to ignore entirely, comma-separated:
                  accents, case, ij, punctuation, spacing, unicode
--cosmetic=LIST   differences that make a group "cosmetic"
                  [default: accents,case,punctuation,spacing,unicode]
--report=FILE     write the report to FILE instead of standard output
--failures=FILE   write the names of differing pages to FILE
--max-pages=N     pages listed per group [default: 12]
--max-lines=N     lines of diff shown per group [default: 40]
--max-groups=N    groups shown (0 = all) [default: 0]
--help            this text

Filters:
accents      all accents (á é ő ǽ etc.) and the ligatures æ œ, in all languages
case         upper and lower case
ij           i and j
punctuation  . , : ; ! ? and quotation marks
spacing      all white space
unicode      characters that look the same (Unicode NFC), e.g. a decomposed
             accent, or a Greek question mark for a semicolon
USAGE

my @ignore;
my @cosmetic;
my $report;
my $failures;
my $max_pages = 12;
my $max_lines = 40;
my $max_groups = 0;
my $help = 0;

GetOptions(
  'ignore=s' => \@ignore,
  'cosmetic=s' => \@cosmetic,
  'report=s' => \$report,
  'failures=s' => \$failures,
  'max-pages=i' => \$max_pages,
  'max-lines=i' => \$max_lines,
  'max-groups=i' => \$max_groups,
  'help' => \$help,
) or die $USAGE;

if ($help) { print $USAGE; exit 0; }
die $USAGE unless @ARGV == 2;
my ($before, $after) = @ARGV;
-d $before or die "$before is not a folder\n";
-d $after or die "$after is not a folder\n";

my %filters = map { $_ => 1 } qw(accents case ij punctuation spacing unicode);
@ignore = map { split /\s*,\s*/ } @ignore;
@cosmetic = @cosmetic ? (map { split /\s*,\s*/ } @cosmetic) : qw(accents case punctuation spacing unicode);

for (@ignore, @cosmetic) {
  die "Unknown filter '$_'\n" unless $filters{$_};
}

binmode(STDOUT, ':encoding(UTF-8)');
binmode(STDERR, ':encoding(UTF-8)');

# Column names for the "where" labels
my @col_names = ('Latin', manifest_value($after, 'lang2') || 'English');

# Find the pages in both snapshots
my %pages;

for my $side ([$before, 'before'], [$after, 'after']) {
  my ($dir, $name) = @$side;
  find(
    sub {
      return unless -f && /\.html$/;
      my $rel = substr($File::Find::name, length($dir) + 1);
      $pages{$rel}{$name} = 1;
    },
    $dir,
  );
}

my @only_before = sort grep { !$pages{$_}{after} } keys %pages;
my @only_after = sort grep { !$pages{$_}{before} } keys %pages;
my @common = sort grep { $pages{$_}{before} && $pages{$_}{after} } keys %pages;
die "No pages to compare\n" unless @common;

my %groups;        # key => {old => [...], new => [...], pages => [...], where => {...}}
my %err_groups;    # normalized line => {line => ..., pages => [...]}
my %differ;        # page => 1

# Compare the pages in parallel: each worker takes every Nth page and stores
# its results in a file, which are then merged.
my $jobs = cpu_count();
my $tmp = tempdir(CLEANUP => 1);
my %workers;

for my $w (0 .. $jobs - 1) {
  my @mine = @common[grep { $_ % $jobs == $w } 0 .. $#common];
  next unless @mine;
  my $pid = fork();
  die "fork: $!\n" unless defined $pid;

  if ($pid == 0) {
    nstore(compare_pages(\@mine), "$tmp/$w") or exit 2;
    exit 0;
  }
  $workers{$pid} = $w;
}

while ((my $pid = wait()) > 0) {
  my $w = delete $workers{$pid};
  next unless defined $w;
  die "A worker failed\n" if $?;
  my $r = retrieve("$tmp/$w");
  $differ{$_} = 1 for keys %{$r->{differ}};

  for my $key (keys %{$r->{groups}}) {
    my $src = $r->{groups}{$key};
    my $g = $groups{$key} ||= {
      old => $src->{old},
      new => $src->{new},
      pages => [],
      where => {},
    };
    push @{$g->{pages}}, @{$src->{pages}};
    $g->{where}{$_} += $src->{where}{$_} for keys %{$src->{where}};
  }

  for my $key (keys %{$r->{err_groups}}) {
    my $src = $r->{err_groups}{$key};
    my $g = $err_groups{$key} ||= {
      line => $src->{line},
      pages => [],
    };
    push @{$g->{pages}}, @{$src->{pages}};
  }
}
@{$_->{pages}} = sort @{$_->{pages}} for values %groups, values %err_groups;
my $compared = @common;
my %per_version;    # version => number of pages that differ

for (keys %differ) {
  my ($version) = m{^([^/]+)/};
  $per_version{$version // ''}++;
}

# Tag and order the groups
for my $g (values %groups) {
  my $old = join(' ', map { normalize($_, @cosmetic) } @{$g->{old}});
  my $new = join(' ', map { normalize($_, @cosmetic) } @{$g->{new}});
  s/\s+/ /g, s/^ | $//g for $old, $new;
  $g->{cosmetic} = $old eq $new;
}
my @ordered =
  sort { $a->{cosmetic} <=> $b->{cosmetic} || @{$b->{pages}} <=> @{$a->{pages}} || $a->{pages}[0] cmp $b->{pages}[0] }
  values %groups;
my @err_ordered = sort { @{$b->{pages}} <=> @{$a->{pages}} || $a->{line} cmp $b->{line} } values %err_groups;

# Report
my $out = \*STDOUT;

if ($report) {
  undef $out;
  open($out, '>:encoding(UTF-8)', $report) or die "$report: $!\n";
}

my $substantive = grep { !$_->{cosmetic} } @ordered;
my $n_differ = keys %differ;
print $out "BEFORE: $before\n", manifest($before);
print $out "AFTER:  $after\n", manifest($after);
print $out "\n";
print $out "Ignoring: " . join(', ', @ignore) . "\n" if @ignore;
print $out "$n_differ of $compared pages differ. ";
print $out scalar(@ordered)
  . " distinct changes, $substantive substantive and "
  . (@ordered - $substantive)
  . " cosmetic ("
  . join(', ', @cosmetic) . ").\n";
print $out (@err_ordered == 1 ? "1 new kind" : scalar(@err_ordered) . " new kinds") . " of warning or error.\n"
  if @err_ordered;
print $out "Pages only in BEFORE: " . scalar(@only_before) . "\n" if @only_before;
print $out "Pages only in AFTER: " . scalar(@only_after) . "\n" if @only_after;

if (%per_version) {
  print $out "\nPages that differ, by version:\n";
  printf $out "  %5d  %s\n", $per_version{$_}, $_
    for sort { $per_version{$b} <=> $per_version{$a} || $a cmp $b } keys %per_version;
}

for my $list ([\@only_before, 'BEFORE'], [\@only_after, 'AFTER']) {
  next unless @{$list->[0]};
  print $out "\nOnly in $list->[1]:\n";
  print $out "  $_\n" for limit($list->[0], $max_pages);
}

my $i = 0;

for my $g (@err_ordered) {
  $i++;
  print $out "\n", '=' x 78, "\n";
  print $out "NEW WARNING $i: " . pages(scalar @{$g->{pages}}) . "\n";
  print $out "  $_\n" for limit($g->{pages}, $max_pages);
  print $out '-' x 78, "\n$g->{line}\n";
}

$i = 0;

for my $g (@ordered) {
  last if $max_groups && $i >= $max_groups;
  $i++;
  my @where = sort { $g->{where}{$b} <=> $g->{where}{$a} || $a cmp $b } keys %{$g->{where}};
  print $out "\n", '=' x 78, "\n";
  printf $out "CHANGE %d: %s%s\n", $i, pages(scalar @{$g->{pages}}), $g->{cosmetic} ? ' (cosmetic)' : '';

  for (limit(\@where, 4, 'places')) {
    my $n = $g->{where}{$_};
    print $out "where: $_" . ($n && $n > 1 ? " ($n times)" : '') . "\n";
  }
  print $out "pages:\n";
  print $out "  $_\n" for limit($g->{pages}, $max_pages);
  print $out '-' x 78, "\n";
  my @lines = ((map {"- $_"} @{$g->{old}}), (map {"+ $_"} @{$g->{new}}));
  print $out "$_\n" for limit(\@lines, $max_lines, 'lines');
}

if ($max_groups && @ordered > $max_groups) {
  print $out "\n... and " . (@ordered - $max_groups) . " more changes (see --max-groups)\n";
}

if ($report) {
  close $out;
  print "$n_differ of $compared pages differ: " . scalar(@ordered) . " distinct changes, $substantive substantive";
  print ", " . (@err_ordered == 1 ? "1 new kind" : scalar(@err_ordered) . " new kinds") . " of warning or error"
    if @err_ordered;
  print ". Report in $report\n";
}

if ($failures) {
  open(my $fh, '>', $failures) or die "$failures: $!\n";
  print $fh "$_\n" for sort keys %differ;
  close $fh;
}

exit($n_differ || @only_before || @only_after ? 1 : 0);

# compare_pages(\@pages)
# Compare each page in BEFORE and AFTER. Returns {groups, err_groups, differ}.
sub compare_pages {
  my $list = shift;
  my (%groups, %err_groups, %differ);

  for my $page (@$list) {
    my $old_html = slurp("$before/$page");
    my $new_html = slurp("$after/$page");
    (my $err = $page) =~ s/\.html$/.err/;
    my $old_err = -f "$before/$err" ? slurp("$before/$err") : '';
    my $new_err = -f "$after/$err" ? slurp("$after/$err") : '';

    # Warnings and errors: report lines that are new.
    if ($new_err ne $old_err) {
      my %old = map { norm_err($_) => 1 } split /\n/, $old_err;
      my %new_seen;

      for my $line (split /\n/, $new_err) {
        my $n = norm_err($line);
        next if $old{$n} || $new_seen{$n}++;
        my $g = $err_groups{$n} ||= {
          line => $line,
          pages => [],
        };
        push @{$g->{pages}}, $page;
        $differ{$page} = 1;
      }
    }

    next if strip_headers($old_html) eq strip_headers($new_html);

    my ($old_text, $old_where) = page_text($old_html);
    my ($new_text, $new_where) = page_text($new_html);
    my @a = map { normalize($_, @ignore) } @$old_text;
    my @b = map { normalize($_, @ignore) } @$new_text;
    my $diff = Algorithm::Diff->new(\@a, \@b);

    while ($diff->Next) {
      next if $diff->Same;

      my @old = $diff->Items(1) ? @$old_text[$diff->Range(1)] : ();
      my @new = $diff->Items(2) ? @$new_text[$diff->Range(2)] : ();
      my $where = @old ? $old_where->[$diff->Min(1)] : $new_where->[$diff->Min(2)];
      my $key = join("\n", (map {"-$_"} $diff->Items(1)), (map {"+$_"} $diff->Items(2)));
      my $g = $groups{$key} ||= {
        old => \@old,
        new => \@new,
        pages => [],
        where => {},
      };

      push @{$g->{pages}}, $page unless @{$g->{pages}} && $g->{pages}[-1] eq $page;
      $g->{where}{$where}++;
      $differ{$page} = 1;
    }
  }
  return {
    groups => \%groups,
    err_groups => \%err_groups,
    differ => \%differ,
  };
}

sub cpu_count {
  return $ENV{NUMBER_OF_PROCESSORS} if ($ENV{NUMBER_OF_PROCESSORS} // '') =~ /^[1-9]\d*$/;    # Windows

  for my $cmd ('nproc', 'sysctl -n hw.ncpu', 'getconf _NPROCESSORS_ONLN') {
    my $n = `$cmd 2>/dev/null`;
    return $1 if defined $n && $n =~ /^(\d+)/ && $1 > 0;
  }
  return 4;
}

sub slurp {
  my $file = shift;
  open(my $fh, '<:encoding(UTF-8)', $file) or die "$file: $!\n";
  local $/;
  my $s = <$fh>;
  return $s // '';
}

sub manifest {
  my $dir = shift;
  return '' unless -f "$dir/MANIFEST";
  return join('', map {"  $_\n"} split /\n/, slurp("$dir/MANIFEST"));
}

sub pages {
  my $n = shift;
  return $n == 1 ? "1 page" : "$n pages";
}

sub manifest_value {
  my ($dir, $key) = @_;
  return unless -f "$dir/MANIFEST";
  my ($v) = slurp("$dir/MANIFEST") =~ /^\Q$key\E: (.*)$/m;
  return $v;
}

sub limit {
  my ($list, $max, $what) = @_;
  $what ||= 'more';
  return @$list if !$max || @$list <= $max;
  return (@$list[0 .. $max - 1], '... and ' . (@$list - $max) . ($what eq 'more' ? ' more' : " more $what"));
}

# Remove what changes from run to run (cookie expiry times) or does not
# matter (HTTP headers, the page head).
sub strip_headers {
  my $s = shift;
  $s =~ s/^.*?<BODY[^>]*>//si;
  return $s;
}

# Normalize a warning so that line numbers and dates don't make it new.
sub norm_err {
  my $s = shift;
  $s =~ s/\[\w{3} \w{3} [ \d]\d \d\d:\d\d:\d\d \d{4}\] //g;    # CGI::Carp timestamps, also nested
  $s =~ s{\S*/(web/cgi-bin/)}{$1}g;                            # checkout path (base tree or working tree)
  $s =~ s/ line \d+/ line N/g;
  $s =~ s/\d{1,2}-\d{1,2}-\d{4}/DATE/g;
  return $s;
}

# page_text($html)
# Reduce a page to lines of text. Returns two array refs: the lines, and for
# each line where it is ("Ad Laudes | Hymnus | Latin"). The section is the
# last red heading seen in the same column.
sub page_text {
  my $html = strip_headers(shift);
  $html =~ s/<!--.*?-->//sg;
  $html =~ s/<(SCRIPT|STYLE)\b.*?<\/\1>//sgi;
  my (@lines, @where, %section);
  my ($hour, $col, $in_h2, $in_heading, $heading) = ('', 0, 0, 0, '');
  my $text = '';

  my $flush = sub {
    my $t = decode_entities($text);
    $text = '';
    $t =~ s/\s+/ /g;
    $t =~ s/^ | $//g;
    return unless length $t;

    if ($in_h2) {
      $hour = $t;
      %section = ();
      return;
    }
    push @lines, $t;
    my @w = ($hour || 'top of page');
    push @w, $section{$col} if $col && $section{$col};
    push @w, $col_names[$col - 1] // "column $col" if $col;
    push @where, join(' | ', @w);
  };

  for my $bit (split /(<[^<>]*>)/, $html) {
    if ($bit !~ /^</) {
      $text .= $bit;
      $heading .= $bit if $in_heading;
      next;
    }

    if ($bit =~ /^<FONT\s+SIZE=['"]?\+1\b/i && $col) {
      $in_heading = 1;
      $heading = '';
    } elsif ($in_heading && $bit =~ /^<\/FONT/i) {
      $in_heading = 0;
      my $h = decode_entities($heading);
      $h =~ s/\s+/ /g;
      $h =~ s/^ | $//g;
      $section{$col} = $h if length $h;
    } elsif ($bit =~ /^<(br|\/?p\b|\/?tr\b|\/?td\b|\/?table\b|\/?h\d|\/?div\b|\/?li\b|\/?center\b)/i) {
      $flush->();
      my $tag = lc $1;

      if ($tag eq 'h2') {
        $in_h2 = 1;
      } elsif ($tag eq '/h2') {
        $in_h2 = 0;
      } elsif ($tag eq 'tr') {
        $col = 0;
      } elsif ($tag eq 'td') {
        $col++;
      }
    }
  }
  $flush->();
  return (\@lines, \@where);
}

sub decode_entities {
  my $s = shift;
  my %ent = (
    nbsp => ' ',
    ensp => ' ',
    emsp => ' ',
    thinsp => ' ',
    amp => '&',
    lt => '<',
    gt => '>',
    quot => '"',
    apos => "'",
    darr => '↓',
    uarr => '↑',
    larr => '←',
    rarr => '→',
    dagger => '†',
    middot => '·',
    mdash => '—',
    ndash => '–',
  );
  $s =~ s/&#x([0-9a-f]+);/chr(hex $1)/gie;
  $s =~ s/&#(\d+);/chr($1)/ge;
  $s =~ s/&(\w+);/exists $ent{$1} ? $ent{$1} : "&$1;"/ge;
  return $s;
}

sub normalize {
  my ($s, @f) = @_;

  # First, so that the other filters see composed characters.
  $s = NFC($s) if grep { $_ eq 'unicode' } @f;

  for (@f) {
    if ($_ eq 'accents') {
      $s = NFD($s);
      $s =~ s/\p{Mn}//g;
      $s =~ s/æ/ae/g;
      $s =~ s/Æ/Ae/g;
      $s =~ s/œ/oe/g;
      $s =~ s/Œ/Oe/g;
    } elsif ($_ eq 'case') {
      $s = lc $s;
    } elsif ($_ eq 'ij') {
      $s =~ tr/Jj/Ii/;
    } elsif ($_ eq 'punctuation') {
      $s =~ s/[.,:;!?¡¿"“”«»„‘’]+/ /g;
      $s =~ s/ +/ /g;
      $s =~ s/^ | $//g;
    } elsif ($_ eq 'spacing') {
      $s =~ s/\s+//g;
    }
  }
  return $s;
}
