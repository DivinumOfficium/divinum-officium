#!/usr/bin/perl
# What the site used to print, against what it prints now.
#
# The other checks all reason from the elogia pool: they ask whether it is
# consistent with itself, with the index and with the books it was built
# from.  None of them can see something the old site showed and the new
# one does not, because the pool is the only thing they know.  This reads
# the day files as they stood before the refactor -- the flat martyrology,
# one elogium per line, a directory per Latin recension -- renders the same
# day both ways, and accounts for every line that moved.
#
# A difference is not a fault.  Nearly all of them are the point of the
# refactor and each has to be named:
#
#   order     the vernacular follows the Latin index now, not its own file
#   rubric    the index drops the entry under this version, and the old
#             site had no way to know that: one flat file served them all
#   fallback  the column has no words of its own for the entry and is
#             given the fallback language's, which is new: the old site
#             took the whole day from one file or not at all
#   crossday  the index takes the entry from another day's file
#   split     the book ran two elogia onto one line and the pool holds two
#   join      the book broke one elogium over two lines and the pool holds
#             one
#   book      Latin only: the old site read a different file per recension
#             and the pool renders all of them from one
#   intended  a change made on purpose to what the reader is given, listed
#             one by one in @INTENDED with the reason
#
# The whole rendering is compared, heading and all, not the elogia alone:
# a book's own notes and calendar lines were moved into the day's heading,
# and reading past the separator would call them lost when they are three
# lines further up the same page.
#
# Anything left over is a real change in what the reader is given, and
# fails.
#
#   perl differential.pl --old <tree>
#
# where <tree> is a checkout of the old web/www/horas, which
#   git archive <commit> web/www/horas | tar -x -C <tree>
# will make.
use strict;
use warnings;
use utf8;
use FindBin;
use Getopt::Long;
use lib "$FindBin::Bin/../../web/cgi-bin";
use lib "$FindBin::Bin/internal";
use Unicode::Normalize qw(NFD);
use DivinumOfficium::FileIO qw(do_read);
use MartyrLib qw(all_days pool_read elogia_path);

binmode STDOUT, ':encoding(utf-8)';

our ($datafolder, $version, $langfb);
$datafolder = "$FindBin::Bin/../../web/www/horas";
$langfb = 'English';

my ($old, $verbose);
GetOptions(
  'old=s' => \$old,
  'verbose' => \$verbose,
) or die "usage: differential.pl --old <tree> [--verbose]\n";
die "usage: differential.pl --old <tree>\n" unless $old && -d $old;

do "$FindBin::Bin/../../web/cgi-bin/DivinumOfficium/SetupString.pl"
  or die "failed to load SetupString.pl: " . ($@ || $!);
do "$FindBin::Bin/../../web/cgi-bin/horas/specials/specprima.pl"
  or die "failed to load specprima.pl: " . ($@ || $!);
*main::checklatinfile = sub { }

  unless defined &main::checklatinfile;

our @days = all_days();
my @langs = qw(Latin English Espanol Francais Italiano Polski Bohemice Portugues);

# name, the string the renderer tests, the suffix the old tree kept the
# Latin recension in
my @versions = (
  ['Divino Afflatu', 'Divino Afflatu', ''],
  ['Reduced 1955', 'Reduced 1955', '1955R'],
  ['Rubrics 1960', 'Rubrics 1960', '1960'],
  ['Tridentine - 1570', 'Tridentine - 1570', '1570'],
);

sub deaccent {
  my $t = NFD(shift);
  $t =~ s/\p{M}//g;
  $t =~ s/æ/ae/g;
  $t =~ s/Æ/AE/g;
  $t =~ s/œ/oe/g;
  $t =~ s/Œ/OE/g;
  return $t;
}

sub norm {
  my $t = shift;
  return '' unless defined $t;
  $t =~ s/^=//;
  $t = lc deaccent($t);
  $t =~ s/[^a-z0-9]+/ /g;
  $t =~ s/^ | $//g;
  return $t;
}

#*** old_body($lang, $day, $sfx)
# The elogia the old site would have printed: the flat file for the
# recension, falling back to the plain one when that recension kept no
# directory of its own, and to the fallback language when the language
# kept no such day -- which is what checkfile did for it.
sub old_body {
  my ($lang, $day, $sfx) = @_;
  my @try = ("$old/$lang/Martyrologium$sfx/$day.txt", "$old/$lang/Martyrologium/$day.txt");
  push @try, "$old/$langfb/Martyrologium/$day.txt" unless $lang eq 'Latin';
  push @try, "$old/Latin/Martyrologium/$day.txt";
  my ($file) = grep { -e $_ } @try;
  return () unless $file;
  my @l = do_read($file);
  chomp @l;
  return grep { /\S/ && !/^\s*_\s*$/ } @l;
}

#*** new_body($lang, $day)
# The same day out of the pool.
sub new_body {
  my ($lang, $day) = @_;
  return grep { /\S/ && !/^\s*_\s*$/ } martyrologium_elogia($lang, $day);
}

#*** own_keys($lang, $day)
# The keys this language has words of its own for, as 'MM-DD:Key'.
# Anything else on its page was given it by the fallback.
sub own_keys {
  my ($lang, $day) = @_;
  my $own = main::_elogia_own($lang, $day) || {};
  return map { ("$day:$_" => 1) } grep {
    grep { defined $_->[1] }
      @{$own->{$_}}
  } keys %$own;
}

#*** named_in($lang, $day)
# What that day's index names under the version in force, as 'MM-DD:Key'.
sub named_in {
  my ($lang, $day) = @_;
  my $s = setupstring($lang, "Martyrologium/$day.txt", 'resolve@' => &RESOLVE_NONE)
    or return ();
  my %out;

  foreach my $line (split /\n/, ($s->{Martyrologium} // '')) {
    next unless $line =~ m{^\@(?:Martyrologium/(\d\d-\d\d))?:(.+?)\s*$};
    $out{($1 || $day) . ":$2"} = 1;
  }
  return %out;
}

#*** elsewhere($day)
# Every other day this one's index reaches into, under any version.
#
# Asking only the version in hand is not enough.  A feast the recensions
# put on different days is written as a cross-day reference in the version
# that moved it and nothing at all in the version that did not, so under
# Divino Afflatu the 11th of May says nothing about Philip and James -- it
# is the 1st of May that keeps them -- and the day would look as though it
# had lost an elogium.  The union over the versions is what says where
# else to look.
sub elsewhere {
  my $day = shift;
  my $was = $version;
  my %out;

  foreach my $v (@versions) {
    $version = $v->[1];
    my $s = setupstring('Latin', "Martyrologium/$day.txt", 'resolve@' => &RESOLVE_NONE)
      or next;

    foreach my $line (split /\n/, ($s->{Martyrologium} // '')) {
      $out{$1} = 1 if $line =~ m{^\@Martyrologium/(\d\d-\d\d):};
    }
  }
  $version = $was;
  my ($i) = grep { $days[$_] eq $day } 0 .. $#days;
  $out{$days[$i - 1]} = $out{$days[($i + 1) % @days]} = 1 if defined $i;
  return sort keys %out;
}

#*** made_of($line, \@pieces)
# True when the line is exactly some run of the pieces laid end to end.
# That is a book printing two elogia as one line against a pool holding
# them apart, and the other way about.
sub made_of {
  my ($line, $pieces) = @_;
  my @p = grep { $_ ne '' && $_ ne $line } @$pieces;
  return 0 unless @p;
  my %seen;
  my $walk;

  $walk = sub {
    my $rest = shift;
    return 1 if $rest eq '';
    return 0 if $seen{$rest}++;

    foreach my $piece (@p) {
      next unless index($rest, $piece) == 0;
      my $tail = substr($rest, length $piece);
      $tail =~ s/^ //;
      return 1 if $walk->($tail);
    }
    return 0;
  };
  return $walk->($line);
}

#*** holder($lang, $day, $line, \@also)
# Which day's which key this line is part of, as 'MM-DD:Key'.  The day is
# part of the answer because the same key on two days is two saints.
sub holder {
  my ($lang, $day, $line, $also) = @_;
  my $loose;

  foreach my $d ($day, @{$also || []}) {
    my $path = elogia_path($lang, $d);
    next unless -e $path;
    my $pool = pool_read($path, $d);

    foreach my $raw (@{$pool->{order}}) {
      (my $key = $raw) =~ s/\]\s*\(.*$//;
      next if $key eq 'Separatio';
      my $t = norm($pool->{sections}{$raw} // '');
      next unless $t ne '';
      return "$d:$key" if $t eq $line;

      # One entry's words can lie inside another's -- the 23rd of February
      # keeps the vigil of Saint Matthias twice, once plainly and once
      # with the note that a leap year moves it -- so a whole match has to
      # be looked for everywhere before a partial one is taken.
      $loose = "$d:$key"
        if !defined $loose && (index($t, $line) >= 0 || index($line, $t) >= 0);
    }
  }
  return $loose;
}

# Changes made on purpose, which the old site cannot account for because
# the old site is what they change.  Each one is a decision about the text
# and is written down here rather than classified away, so that it stays
# visible and everything else can stay at nought.
my @INTENDED = (
  {
    lang => 'Espanol',
    day => '04-18',
    line => 'beato andres hibernon fraile',
    why => 'the Spanish list prints him twice; one saint is one entry',
  }, {
    lang => 'Francais',
    day => '12-03',
    line => 'le 3 decembre est commemoree la naissance dans la vie eternelle',
    why => 'master\'s 12-03 is a copy of 12-02 under a new date line; the day keeps its own text',
  }, {
    lang => 'Francais',
    day => '12-03',
    line => 'le 3 des nones de decembre',
    why => 'the date line of that copy, which goes with it',
  },
);

sub intended {
  my ($lang, $day, $line) = @_;
  return grep { $_->{lang} eq $lang && $_->{day} eq $day && index($line, $_->{line}) >= 0 } @INTENDED;
}

my (%tally, $fail, $checked);
$fail = $checked = 0;
my %shown;

my %unexplained;

sub account {
  my ($kind, $where, $what, $line) = @_;

  if ($kind eq 'UNEXPLAINED' && defined $line) {
    my ($lang, $day) = split ' ', $where;

    if (intended($lang, $day, $line)) {
      $tally{intended}++;
      return;
    }
  }
  $tally{$kind}++;
  return unless $kind eq 'UNEXPLAINED';
  $fail++;
  my ($lang) = split ' ', $where;
  my $dir = $what =~ /^gone/ ? 'gone' : 'new';
  $unexplained{"$lang $dir"}{n}++;
  push @{$unexplained{"$lang $dir"}{eg}}, "$where: $what"
    if @{$unexplained{"$lang $dir"}{eg} || []} < ($verbose ? 40 : 3);
}

foreach my $lang (@langs) {
  foreach my $v (@versions) {
    $version = $v->[1];

    foreach my $day (@days) {
      my @o = old_body($lang, $day, $v->[2]);
      next unless @o;
      my @n = new_body($lang, $day);
      $checked++;
      my @on = map { norm($_) } @o;
      my %in_old = map { $_ => 1 } @on;

      # A heading line with nothing above it to be the same day as is
      # reworded by the renderer (_unsame in specprima.pl): the book's line,
      # said without the 'same'.  It is read back as the line it was.
      my %back = map { norm(main::_unsame($_, $lang)) => norm($_) } @o;
      my @nn = map { my $x = norm($_); $in_old{$x} ? $x : ($back{$x} // $x) } @n;
      my %in_new = map { $_ => 1 } @nn;

      # and a book line announcing two feasts is held as two entries, the
      # second of which opens the heading when the version drops the first,
      # reworded the same way: so each sentence of an old line is also read
      # as it would be said at the head
      my @on_alt;

      foreach my $o (@o) {
        while ($o =~ /(?:^|[.;]\s+)(?=\S)/g) {
          my $p = pos($o);
          push @on_alt, norm(substr($o, 0, $p) . main::_unsame(substr($o, $p), $lang));
        }
      }

      # same lines, another order: the index decides the order now
      if (join("\0", sort @on) eq join("\0", sort @nn)) {
        $tally{order}++ if join("\0", @on) ne join("\0", @nn);
        next;
      }

      # the index for this version, to say whether a loss was meant
      my $s = setupstring($lang, "Martyrologium/$day.txt", 'resolve@' => &RESOLVE_NONE);

      # Named where from: a key can be this day's and another day's at
      # once, and mean two different saints.  Under 1960 the two feasts of
      # Saint Peter's Chair become one, so 22 February drops its own
      # [Petri], the Chair at Antioch, and takes 18 January's [Petri], the
      # Chair at Rome, in its place.  A single set of names cannot tell
      # the entry that went from the entry that came.
      my (%named, %crossday);
      my @elsewhere = elsewhere($day);

      foreach my $line (split /\n/, ($s->{Martyrologium} // '')) {
        next unless $line =~ m{^\@(?:Martyrologium/(\d\d-\d\d))?:(.+?)\s*$};
        $named{($1 || $day) . ":$2"} = 1;
        $crossday{"$1:$2"} = 1 if $1;
      }
      my %own = own_keys($lang, $day);

      foreach my $line (@on) {
        next if $in_new{$line};
        next if made_of($line, \@nn) && do { $tally{split}++; 1 };

        # the book broke one elogium over two lines and the pool holds it
        # whole, so the printed line is part of what comes out
        next if grep { index($_, $line) >= 0 } @nn and do { $tally{join}++; 1 };
        my $key = holder($lang, $day, $line, \@elsewhere);

        # A language with no day of its own was given the fallback's whole
        # file before and is given the fallback's entries now, so the line
        # that went missing is the fallback's and has to be looked for
        # where the fallback keeps it.
        unless (defined $key) {
          $key = holder($langfb, $day, $line, \@elsewhere);
          $key = holder('Latin', $day, $line, \@elsewhere) unless defined $key;
        }

        if (defined $key) {
          my ($where) = split /:/, $key;

          if ($where eq $day) {
            account(
              $named{$key} ? 'UNEXPLAINED' : 'rubric',
              "$lang $day $v->[0]",
              $named{$key} ? "gone from the page: " . substr($line, 0, 70) : "dropped [$key]", $line,
            );
            next;
          }

          # it lives on another day.  Whether that day prints it under this
          # version is the difference between a feast that moved and one
          # the version does not keep at all.
          my %there = named_in($lang, $where);
          account(
            $there{$key} ? 'moved' : 'rubric',
            "$lang $day $v->[0]",
            $there{$key} ? "[$key] is on another day" : "dropped [$key]",
          );
          next;
        }

        # Latin read a different book per recension, and a recension that
        # words an elogium its own way has a section of its own; the old
        # line is then that other book's wording of something we do print
        if ($lang eq 'Latin' && $v->[2] ne '') {
          account('book', "$lang $day $v->[0]", 'recension wording');
          next;
        }
        account("UNEXPLAINED", "$lang $day $v->[0]", "gone from the page: " . substr($line, 0, 70), $line);
      }

      foreach my $line (@nn) {
        next if $in_old{$line};
        next if made_of($line, \@on) && do { $tally{join}++; 1 };

        # the book ran two elogia onto one line and the pool holds them
        # apart, so each piece is new as a line and old as words
        next if grep { index($_, $line) >= 0 } @on, @on_alt and do { $tally{split}++; 1 };
        my $key = holder($lang, $day, $line, \@elsewhere);

        # words this column has none of its own for: the fallback's
        unless (defined $key) {
          my $lent = holder($langfb, $day, $line, \@elsewhere);
          $lent = holder('Latin', $day, $line, \@elsewhere) unless defined $lent;

          if (defined $lent && !$own{$lent}) {
            account('fallback', "$lang $day $v->[0]", "[$lent] from $langfb");
            next;
          }
          $key = $lent;
        }

        if (defined $key && $crossday{$key}) {
          account('crossday', "$lang $day $v->[0]", "[$key] from another day");
          next;
        }

        if ($lang eq 'Latin' && $v->[2] ne '') {
          account('book', "$lang $day $v->[0]", 'recension wording');
          next;
        }

        # a vernacular line the old site never showed under this version,
        # because one flat file served every version
        if (defined $key && $named{$key}) {
          account('rubric', "$lang $day $v->[0]", "[$key] now shown");
          next;
        }
        account("UNEXPLAINED", "$lang $day $v->[0]", "new on the page: " . substr($line, 0, 70), $line);
      }

      # How many times, and not only whether.  A line the book prints
      # twice and the page prints once is a loss the two passes above
      # cannot see, because both of them ask after a line's presence and
      # a repeat is present either way.
      my (%oc, %nc);
      $oc{$_}++ foreach @on;
      $nc{$_}++ foreach @nn;

      foreach my $line (sort keys %oc) {
        next unless $nc{$line};
        next if $nc{$line} == $oc{$line};
        account(
          'UNEXPLAINED',
          "$lang $day $v->[0]",
          sprintf('gone from the page: printed %d times, now %d: %s', $oc{$line}, $nc{$line}, substr($line, 0, 46)),
          $line,
        );
      }
    }
  }
}

printf "\n%d day-version-language renderings compared\n", $checked;
printf "  %-10s %d\n", $_, $tally{$_} foreach sort grep { $_ ne 'UNEXPLAINED' } keys %tally;

if ($fail) {
  print "\nunexplained:\n";

  foreach my $k (sort { $unexplained{$b}{n} <=> $unexplained{$a}{n} } keys %unexplained) {
    printf "  %-18s %5d\n", $k, $unexplained{$k}{n};
    print "      $_\n" foreach @{$unexplained{$k}{eg}};
  }
}
printf "\n%s\n", $fail ? "$fail UNEXPLAINED" : 'every difference accounted for';
exit($fail ? 1 : 0);
