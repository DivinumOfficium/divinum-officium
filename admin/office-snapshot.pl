#!/usr/bin/perl
#
# office-snapshot.pl - generate the Office (and optionally the Mass) for many
# dates and rubrical versions, saving the HTML of each day for comparison with
# office-diff.pl.
#
# Run it once on unchanged code and data and once with your changes, then
# compare the two output folders. admin/office-compare.sh does all of this in
# one command.
#
# The pages are produced by running Pofficium.pl (and missa.pl) from the
# command line, so no web server is needed. Adapted from testgen.sh, a script
# by FAJ-Munich based on Stepan Srubar's EPUB generator.
#
# Output layout:
#   OUT/MANIFEST                  what was generated, from which checkout
#   OUT/<version>/YYYY-MM-DD.html all the Hours of one day
#   OUT/<version>/YYYY-MM-DD.err  warnings and errors, if there were any
#   OUT/<version>/YYYY-MM-DD-missa.html (and .err) with --mass
#
use strict;
use warnings;
use utf8;
use Getopt::Long;
use File::Path qw(make_path);
use FindBin qw($Bin);
use Cwd qw(abs_path);
use POSIX qw(strftime);

my $USAGE = <<"USAGE";
Usage: perl admin/office-snapshot.pl --out=DIR [option..]

Generate every Hour of the Office for each date and version and save it
in DIR, for comparison with admin/office-diff.pl.

Options:
--out=DIR          output folder (must not exist or be empty) [required]
--version=VERSION  rubrical version as listed in web/www/horas/horas.dialog,
                   e.g. 'Rubrics 1960 - 1960' (either the displayed or the
                   internal name); may be repeated or comma-separated.
                   'all' (the default) means every version of the Office.
--year=YYYY        every day of the year; may be repeated
--from=MM-DD-YYYY  first date of a range
--to=MM-DD-YYYY    last date of the range [default: --from]
--date=MM-DD-YYYY  a single date; may be repeated
                   [default if no dates are given: the current year]
--lang2=LANGUAGE   second column [default: English]
--votive=VOTIVE    votive Office, e.g. C12 (Parvum B.M.V.) [default: none]
--dioecesis=NAME   local calendar listed in horas.dialog, e.g. Urbis
                   [default: Generale]
--mass             also generate the Mass for each date and version
--no-office        generate only the Mass (implies --mass)
--root=DIR         checkout to generate from [default: the one containing
                   this script]
--jobs=N           how many to run at once [default: number of CPUs]
--quiet            no progress report
--help             this text

Run it with a Perl that has the modules listed in cpanfile installed
(e.g. with: cpanm --installdeps .). The pages are generated with the same
Perl that runs this script.
USAGE

my $out;
my @versions;
my @years;
my ($from, $to);
my @dates;
my $lang2 = 'English';
my $votive = '';
my $dioecesis = '';
my $mass = 0;
my $no_office = 0;
my $root = "$Bin/..";
my $jobs = 0;
my $quiet = 0;
my $help = 0;

GetOptions(
  'out=s' => \$out,
  'version=s' => \@versions,
  'year=i' => \@years,
  'from=s' => \$from,
  'to=s' => \$to,
  'date=s' => \@dates,
  'lang2=s' => \$lang2,
  'votive=s' => \$votive,
  'dioecesis=s' => \$dioecesis,
  'mass!' => \$mass,
  'no-office' => \$no_office,
  'root=s' => \$root,
  'jobs=i' => \$jobs,
  'quiet' => \$quiet,
  'help' => \$help,
) or die $USAGE;

if ($help) { print $USAGE; exit 0; }
die "--out is required\n$USAGE" unless $out;
$mass = 1 if $no_office;
$root = abs_path($root) or die "No such folder: $root\n";
my $office_script = "$root/web/cgi-bin/horas/Pofficium.pl";
my $mass_script = "$root/web/cgi-bin/missa/missa.pl";
die "Not a Divinum Officium checkout: $root\n" unless -f $office_script;

if (-e $out) {
  opendir(my $dh, $out) or die "$out: $!\n";
  my @entries = grep { !/^\.\.?$/ } readdir($dh);
  die "$out is not empty\n" if @entries;
}
make_path($out);
$out = abs_path($out);

# Versions
@versions = map { split /\s*,\s*/ } @versions;
@versions = ('all') unless @versions;
my @known = dialog_list($root, 'versions');

if (grep { lc eq 'all' } @versions) {
  @versions = map { $_->[1] } @known;
} else {
  my %name = map { ($_->[0] => $_->[1], $_->[1] => $_->[1]) } @known;

  for (@versions) {
    if ($name{$_}) {
      $_ = $name{$_};
    } else {
      die "Unknown version '$_'; use a name listed in web/www/horas/horas.dialog\n";
    }
  }
}

# Local calendar
if ($dioecesis) {
  my %name = map { ($_->[0] => $_->[1], $_->[1] => $_->[1]) } dialog_list($root, 'dioecesis');
  $dioecesis = $name{$dioecesis}
    or die "Unknown dioecesis '$dioecesis'; use a name listed in web/www/horas/horas.dialog\n";
}

# Dates, as [year, month, day]
my @days;
push @days, map { year_days($_) } @years;
push @days, date_range(parse_date($from), parse_date($to || $from)) if $from;
push @days, map { parse_date($_) } @dates;
die "--to needs --from\n" if $to && !$from;
@days = year_days((localtime)[5] + 1900) unless @days;
my %seen;
@days = grep { !$seen{"@$_"}++ } sort { $a->[0] <=> $b->[0] || $a->[1] <=> $b->[1] || $a->[2] <=> $b->[2] } @days;

$jobs ||= cpu_count();

# Build the list of tasks
my @tasks;

for my $version (@versions) {
  my $dir = "$out/" . slug($version);
  make_path($dir);

  for my $d (@days) {
    my ($y, $m, $day) = @$d;
    my $mdy = sprintf('%02d-%02d-%04d', $m, $day, $y);
    my $ymd = sprintf('%04d-%02d-%02d', $y, $m, $day);

    unless ($no_office) {
      push @tasks, {
          script => $office_script,
          query => query(
            date1 => $mdy,
            command => 'prayOmnes',
            version => $version,
            lang2 => $lang2,
            votive => $votive,
            dioecesis => $dioecesis,
          ),
          file => "$dir/$ymd",
        };
    }

    if ($mass) {
      push @tasks, {
          script => $mass_script,
          query => query(
            date => $mdy,
            command => 'praySanctaMissa',
            version => $version,
            lang2 => $lang2,
            dioecesis => $dioecesis,
          ),
          file => "$dir/$ymd-missa",
        };
    }
  }
}

write_manifest();

# Run the tasks, $jobs at a time
delete @ENV{qw(QUERY_STRING REQUEST_METHOD HTTP_COOKIE CONTENT_LENGTH CONTENT_TYPE GATEWAY_INTERFACE)};

my $total = @tasks;
my $done = 0;
my $failed = 0;
my %running;
my $start = time;

while (@tasks || %running) {
  while (@tasks && keys(%running) < $jobs) {
    my $task = shift @tasks;
    my $pid = fork();
    die "fork: $!\n" unless defined $pid;

    if ($pid == 0) {
      open(STDOUT, '>', "$task->{file}.html") or die "$task->{file}.html: $!\n";
      open(STDERR, '>', "$task->{file}.err") or die "$task->{file}.err: $!\n";
      exec($^X, $task->{script}, $task->{query}) or die "exec $^X: $!\n";
    }
    $running{$pid} = $task;
  }

  my $pid = wait();
  last if $pid < 0;
  my $task = delete $running{$pid} or next;

  if ($?) {
    $failed++;
    open(my $fh, '>>', "$task->{file}.err");
    print $fh "office-snapshot: exit status " . ($? >> 8) . "\n" if $fh;
  }
  unlink "$task->{file}.err" if -z "$task->{file}.err";
  $done++;

  if (!$quiet && -t STDERR && ($done % 50 == 0 || $done == $total)) {
    printf STDERR "\r%d/%d pages, %d s", $done, $total, time - $start;
  }
}
print STDERR "\n" if !$quiet && -t STDERR;
print STDERR "$failed pages exited with an error; see the .err files\n" if $failed;
print STDERR "Snapshot in $out\n" unless $quiet;
exit($failed ? 1 : 0);

# dialog_list($root, $section)
# The choices in a section of horas.dialog, e.g. [versions], as
# [displayed name, internal name] pairs. An entry
# "A/B" is displayed as A and known internally as B (see unequivocal()
# in DivinumOfficium/RunTimeOptions.pm).
sub dialog_list {
  my ($root, $section) = @_;
  my $file = "$root/web/www/horas/horas.dialog";
  open(my $fh, '<:encoding(UTF-8)', $file) or die "$file: $!\n";
  my $in_section = 0;
  my @list;

  while (<$fh>) {
    s/\r?\n$//;

    if (/^\[(.*)\]/) {
      $in_section = $1 eq $section;
      next;
    }
    next unless $in_section;

    for (split /,/) {
      s/^\s+|\s+$//g;
      next unless length;
      my ($shown, $name) = /^(.*)\/(.*)$/ ? ($1, $2) : ($_, $_);
      push @list, [$shown, $name];
    }
  }
  die "No [$section] found in $file\n" unless @list;
  return @list;
}

sub slug {
  my $s = shift;
  $s =~ s/[^A-Za-z0-9]+/_/g;
  $s =~ s/^_|_$//g;
  return $s;
}

sub query {
  my @pairs;

  while (@_) {
    my ($k, $v) = splice(@_, 0, 2);
    next unless length $v;
    push @pairs, "$k=" . uri_escape($v);
  }
  return join('&', @pairs);
}

sub uri_escape {
  my $s = shift;
  utf8::encode($s) if utf8::is_utf8($s);
  $s =~ s/([^A-Za-z0-9\-_.~])/sprintf('%%%02X', ord($1))/ge;
  return $s;
}

sub parse_date {
  my $s = shift;
  my ($m, $d, $y) = $s =~ /^(\d{1,2})-(\d{1,2})-(\d{4})$/ or die "Bad date '$s': use MM-DD-YYYY\n";
  die "Bad date '$s'\n" if $m < 1 || $m > 12 || $d < 1 || $d > days_in_month($y, $m);
  return [$y + 0, $m + 0, $d + 0];
}

sub days_in_month {
  my ($y, $m) = @_;
  return 29 if $m == 2 && ($y % 4 == 0 && $y % 100 != 0 || $y % 400 == 0);
  return (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)[$m - 1];
}

sub year_days {
  my $y = shift;
  return date_range([$y, 1, 1], [$y, 12, 31]);
}

sub date_range {
  my ($first, $last) = @_;
  my @list;
  my ($y, $m, $d) = @$first;

  while (sprintf('%04d%02d%02d', $y, $m, $d) le sprintf(q(%04d%02d%02d), @$last)) {
    push @list, [$y, $m, $d];

    if (++$d > days_in_month($y, $m)) {
      $d = 1;
      if (++$m > 12) { $m = 1; $y++; }
    }
  }
  return @list;
}

sub cpu_count {
  return $ENV{NUMBER_OF_PROCESSORS} if ($ENV{NUMBER_OF_PROCESSORS} // '') =~ /^[1-9]\d*$/;    # Windows

  for my $cmd ('nproc', 'sysctl -n hw.ncpu', 'getconf _NPROCESSORS_ONLN') {
    my $n = `$cmd 2>/dev/null`;
    return $1 if defined $n && $n =~ /^(\d+)/ && $1 > 0;
  }
  return 4;
}

sub write_manifest {
  my $commit = `git -C "$root" rev-parse --short HEAD 2>/dev/null` || 'unknown';
  chomp $commit;
  my $dirty = `git -C "$root" status --porcelain --untracked-files=no 2>/dev/null`;
  $commit .= ' plus uncommitted changes' if $dirty;
  my $range = @days ? sprintf('%04d-%02d-%02d', @{$days[0]}) . ' to ' . sprintf('%04d-%02d-%02d', @{$days[-1]}) : '';
  open(my $fh, '>:encoding(UTF-8)', "$out/MANIFEST") or die "$out/MANIFEST: $!\n";
  print $fh "root: $root\n";
  print $fh "commit: $commit\n";
  print $fh "generated: " . strftime('%Y-%m-%d %H:%M:%S', localtime) . "\n";
  print $fh "versions: " . join('; ', @versions) . "\n";
  print $fh "dates: " . scalar(@days) . " ($range)\n";
  print $fh "lang2: $lang2\n";
  print $fh "votive: $votive\n" if $votive;
  print $fh "dioecesis: $dioecesis\n" if $dioecesis;
  print $fh "office: " . ($no_office ? 'no' : 'yes') . "\n";
  print $fh "mass: " . ($mass ? 'yes' : 'no') . "\n";
  close $fh;
}
