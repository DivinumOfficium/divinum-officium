#!/usr/bin/perl
# Every entry, in every version, in every language.
#
# verify.pl asks whether each line of the printed books still reaches the
# reader somewhere.  That is a union over the versions: it proves nothing
# about which version an entry comes out under, and it never looks the
# other way, at an entry rendering where no book has one.  This does both,
# entry by entry, over the whole grid.
#
#   rubric      an entry renders under exactly the versions whose book
#               prints it.  The four Latin books settle it: they are the
#               only statement of what each recension has, and the index
#               conditionals are supposed to say the same thing.
#   columns     every language reads the same index, and everything that
#               index names and the language can fill comes out on the
#               page -- and nothing else does.  Both ways: an entry that
#               goes missing is a loss, an entry that appears under a
#               version whose index has dropped it is a different one.
#   holes       what a reader actually sees for each entry: the language's
#               own words, the fallback's, or nothing.  Nothing is only
#               allowed when no language has it at all.
#   shape       the rendering is a martyrology and not a file: no section
#               names, no index lines, no escapes leaking through, and no
#               blank entries.
#   files       the pool is written the way it is read.
#
# Exits non-zero on any of them.
use strict;
use warnings;
use utf8;
use FindBin;
use lib "$FindBin::Bin/../../web/cgi-bin";
use lib "$FindBin::Bin/internal";
use Unicode::Normalize qw(NFD);
use DivinumOfficium::FileIO qw(do_read);
use MartyrLib qw(all_days pool_read pool_write elogia_path);
use Cognates ();

binmode STDOUT, ':encoding(utf-8)';

our ($datafolder, $version, $langfb);
$datafolder = "$FindBin::Bin/../../web/www/horas";
my $legacy = "$FindBin::Bin/../../obsolete/martyrologium-source";
$langfb = 'English';

do "$FindBin::Bin/../../web/cgi-bin/DivinumOfficium/SetupString.pl"
  or die "failed to load SetupString.pl: " . ($@ || $!);
do "$FindBin::Bin/../../web/cgi-bin/horas/specials/specprima.pl"
  or die "failed to load specprima.pl: " . ($@ || $!);
*main::checklatinfile = sub { }

  unless defined &main::checklatinfile;

my @days = all_days();

# name, the directory the books were kept in, the string the renderer tests
#
# The Cistercian recension has no book among the four -- the martyrology it
# reads is a different one, and the Latin of it is still to be written --
# but it has to be asked for all the same: the Czech is Cistercian from end
# to end and every entry in it is worded '(rubrica Cisterciensis)', so a
# grid without that rubric never resolves a single Czech section and
# reports the whole language as though it did not exist.
my @versions = (
  ['Divino Afflatu', '', 'Divino Afflatu'],
  ['Reduced 1955', '1955R', 'Reduced 1955'],
  ['Rubrics 1960', '1960', 'Rubrics 1960'],
  ['Tridentine - 1570', '1570', 'Tridentine - 1570'],
  ['Cisterciensis', undef, 'Monastic Tridentinum Cisterciensis Altovadensis'],
);

my @langs = qw(English Espanol Francais Italiano Polski Bohemice Portugues);
my ($fail, $checked) = (0, 0);
my %seen_report;

#*** problem($check, $where, $what)
# One line per problem, and only the first few of a kind: a rule that goes
# wrong goes wrong on a hundred days, and the hundredth says nothing the
# first did not.
sub problem {
  my ($check, $where, $what) = @_;
  $fail++;
  my $n = ++$seen_report{$check};
  my $cap = (grep { $_ eq '--all' } @ARGV) ? 1e9 : 6;
  print "  $check  $where: $what\n" if $n <= $cap;
  print "  $check  ... and more\n" if $n == $cap + 1;
}

sub norm {
  my $t = shift;
  return '' unless defined $t;
  $t =~ s/^=//mg;
  $t = lc deaccent($t);
  $t =~ s/[^a-z0-9]+/ /g;
  $t =~ s/^ | $//g;
  return $t;
}

#*** deaccent($text)
# Letters alone.  The books are separate transcriptions and accent each
# other's words differently -- the 1570 prints none at all -- so a
# comparison between them has to be blind to that.
#
# Decomposing first is what makes 'Prǽside' and 'Praeside' the same word:
# the accent comes off the ligature as a mark of its own, and the bare
# ligature is then spelt out.  Stripping the marks by table instead leaves
# every accented ligature standing, which reads as a different word.
sub deaccent {
  my $t = NFD(shift);
  $t =~ s/\p{M}//g;
  $t =~ s/æ/ae/g;
  $t =~ s/Æ/AE/g;
  $t =~ s/œ/oe/g;
  $t =~ s/Œ/OE/g;
  return $t;
}

#*** sections($lang, $day)
# The day as the renderer sees it: conditionals applied for the version in
# force, wordings chosen, and whatever the language has not translated
# filled in from the fallback.
sub sections {
  my ($lang, $day) = @_;

  # the constant comes from SetupString.pl, which is loaded at run time
  return setupstring($lang, "Martyrologium/$day.txt", 'resolve@' => &RESOLVE_NONE);
}

#*** index_keys($s)
# The keys the index names, in order, for the version in force.  A line
# that is not a reference is text the day carries in the index itself.
sub index_keys {
  my $s = shift;
  return () unless $s && defined $s->{Martyrologium};
  my @out;

  foreach my $line (split /\n/, $s->{Martyrologium}) {
    next unless $line =~ /\S/;
    next unless substr($line, 0, 1) eq '@';
    push @out, $line =~ m{^\@(?:Martyrologium/(\d\d-\d\d))?:(.+?)\s*$}
      ? [($1 || ''), $2]
      : ['', $line];
  }
  return @out;
}

#*** entry_text($s, $lang, $day, $ref)
# What that index line puts on the page, asked of the renderer itself.
#
# Not $s->{$key}: setupstring lays every language over the Latin, so that
# answers with the Latin for an entry the language has not translated,
# and the renderer will not print it -- a column falls back as far as the
# reader's fallback language and no further.  Reading the layered value
# instead of asking would call an entry present that never comes out.
sub entry_text {
  my ($s, $lang, $day, $ref) = @_;
  my ($other, $key) = @$ref;
  my $line = $other ? "\@Martyrologium/$other:$key" : "\@:$key";
  return main::_elogia_entry($s, $lang, $day, $line);
}

#*** latin_says_any($day)
# Whether the Latin, in the version in force, says any entry on the day,
# beyond its title.
sub latin_says_any {
  my $day = shift;
  my $s = sections('Latin', $day) or return 0;

  return scalar grep {
    my $t = entry_text($s, 'Latin', $day, $_);
    defined $t && $t =~ /\S/ && $t !~ /^\s*\@\S+\s*$/
  } index_keys($s);
}

#*** book_of($lang, $day, $dir)
# The printed book behind this column: the recension's for the Latin, the
# language's own for everyone else.
sub book_of {
  my ($lang, $day, $dir) = @_;
  return book_lines($dir, $day) if $lang eq 'Latin';
  my $f = "$legacy/$lang/Martyrologium/$day.txt";
  return () unless -e $f;
  my @l = grep { /\S/ && !/^\s*_\s*$/ } do_read($f);
  return @l;
}

sub book_lines {
  my ($dir, $day) = @_;
  return () unless defined $dir;    # a recension with no book to check against
  my $f = "$legacy/Latin/Martyrologium$dir/$day.txt";
  return () unless -e $f;
  my @l = grep { /\S/ && !/^\s*_\s*$/ } do_read($f);
  shift @l if @l;                   # the heading
  return @l;
}

# ------------------------------------------------------- 1. rubric conformance
#
# An entry belongs to a version when that version's book prints it.  The
# books were transcribed separately and word things differently, so the
# comparison is on letters alone, and an entry counts as printed when the
# book has its words anywhere -- a book that runs two elogia onto one line
# still prints both.
#
# Which is why a dropped entry is only asked about against the page and
# not against its own key.  A version that runs two elogia together keeps
# them as one section of its own and drops the two, so their words are in
# the book and neither key renders, and nothing at all has gone missing:
# the 1570 prints the Chair of Peter and Saint Prisca on one line, and
# [Petri-2] (rubrica 1570) is that line.
print "rubric conformance -- entries against the four Latin books\n";

foreach my $day (@days) {
  my (%in_version, %text, %page);

  foreach my $v (@versions) {
    $version = $v->[2];
    my $s = sections('Latin', $day) or next;
    my @on;

    foreach my $ref (index_keys($s)) {
      my $key = $ref->[1];
      $in_version{$key}{$v->[0]} = 1;
      my $t = entry_text($s, 'Latin', $day, $ref);
      next unless defined $t && $t =~ /\S/;
      $text{$key}{$v->[0]} = $t;
      push @on, norm($t);
    }
    $page{$v->[0]} = ' ' . join(' ', @on) . ' ';
  }

  foreach my $v (@versions) {
    my @book = book_lines($v->[1], $day);
    next unless @book;
    my $blob = ' ' . join(' ', map { norm($_) } @book) . ' ';
    my $shown = $page{$v->[0]} // '';

    foreach my $key (sort keys %in_version) {
      my $t = $text{$key}{$v->[0]} || $text{$key}{'Divino Afflatu'} || '';
      next unless $t =~ /\S/;           # the Latin does not carry it yet
      my $want = norm($t);
      next unless length $want > 12;    # too short to place safely
      my $in_book = index($blob, $want) >= 0;
      $checked++;

      if ($in_version{$key}{$v->[0]} && !$in_book) {
        problem('rubric', "$day $v->[0] [$key]", 'renders, the book has not got it');
      } elsif (!$in_version{$key}{$v->[0]} && $in_book && index($shown, $want) < 0) {
        problem('rubric', "$day $v->[0] [$key]", 'the book prints it and no entry does');
      }
    }
  }
}
printf "  %d entry-version pairs\n", $checked;

# ------------------------------------------------------------- 2. the columns
#
# Every language reads the same index -- it has none of its own -- and an
# entry either renders for all of them or for none.  A language that has
# not translated one shows the fallback's words, so a hole in one column
# and not the others is a fault, not a gap in the translation.
print "\ncolumns -- the same index, and everything in it, in every language\n";
my $pairs = 0;

foreach my $day (@days) {
  foreach my $v (@versions) {
    $version = $v->[2];
    my $lat = sections('Latin', $day) or next;
    my $want = join('|', map {"$_->[0]:$_->[1]"} index_keys($lat));

    foreach my $lang ('Latin', @langs) {
      my $s = sections($lang, $day);

      unless ($s) {
        problem('columns', "$day $v->[0] $lang", 'no day at all');
        next;
      }
      my @keys = index_keys($s);
      problem('columns', "$day $v->[0] $lang", 'reads a different index than the Latin')
        if join('|', map {"$_->[0]:$_->[1]"} @keys) ne $want;

      # what the index asks for and this language can answer
      my (@want_text, %wanted);

      foreach my $ref (@keys) {
        my $t = entry_text($s, $lang, $day, $ref);
        next unless defined $t && $t =~ /\S/;

        # a note saying the entry is said inside another one puts nothing
        # on the page of its own, which is the whole point of it
        next if $t =~ /^\s*\@\S+\s*$/;

        foreach my $line (split /\n/, $t) {
          next unless $line =~ /\S/;

          # the renderer rewords a heading line that has nothing above it to
          # be the same as (see _unsame in specprima.pl)
          my $alt = norm(main::_unsame($line, $lang));
          push @want_text, [$ref->[1], norm($line), $alt];
          $wanted{norm($line)} = $wanted{$alt} = $ref->[1];
        }
      }

      # what came out, less the heading and the separator, which are the
      # day's own furniture and belong to no entry
      my %got;
      my $head = $s->{Titulus} // '';
      my %furniture = map { (norm($_) => 1, norm(main::_unsame($_, $lang)) => 1) } grep {/\S/} split(/\n/, $head);
      $furniture{norm($s->{Separatio})} = 1 if defined $s->{Separatio};
      $furniture{'_'} = 1;

      my %twice;

      foreach my $line (martyrologium_elogia($lang, $day)) {
        next unless $line =~ /\S/;
        my $n = norm($line);
        next if $n eq '' || $furniture{$n};
        $twice{$n}++;
        $got{$n} = 1;
      }

      # A key can be named twice over, once for the versions that keep the
      # elogium where it always was and once for the version that moved it
      # up the day -- Saint Anthony Mary Claret on the 24th of October --
      # and the two are meant to be worded so that only ever one of them
      # is said.  If both are, the reader is given the elogium twice.
      #
      # Counted against the book, because a book can say a thing twice
      # itself: the Spanish prints Blessed Andrew Hibernon twice over in
      # its list for the 18th of April, and a page that prints him once
      # would be the one not saying what the book says.
      foreach my $n (sort keys %twice) {
        next if $twice{$n} < 2;
        my $in_book = grep { index(norm($_), $n) >= 0 } book_of($lang, $day, $v->[1]);
        next if $twice{$n} <= $in_book;
        problem(
          'columns',
          "$day $v->[0] $lang",
          "on the page $twice{$n} times, in the book $in_book: " . substr($n, 0, 40),
        );
      }

      foreach my $w (@want_text) {
        my ($key, $text, $alt) = @$w;
        next if $text eq '';
        $pairs++;
        problem(
          'columns',
          "$day $v->[0] $lang [$key]",
          'the index names it and the language has it, but it is not on the page',
        ) unless $got{$text} || $got{$alt};
      }

      foreach my $n (sort keys %got) {
        next if $wanted{$n};
        problem('columns', "$day $v->[0] $lang", "on the page but the index does not name it: $n");
      }
    }
  }
}
printf "  %d entry-version-language cells\n", $pairs;

# ---------------------------------------------------------------- 3. the twins
#
# Two keys for one saint.  A book wording an elogium far enough from the
# Latin that the import cannot match it is given a key of its own, and
# that key goes into the index beside the one it doubles.  Every other
# language then fills the first from the fallback while that book fills
# the second, and the column says the same saint twice in two languages.
#
# A book that keeps them apart is proof they are two elogia, whatever they
# have in common; so it is only where no book has both that they are asked
# about, and then by the name the key is made from.
print "\ntwins -- one saint under two keys\n";
my $pairs_seen = 0;

foreach my $day (@days) {
  my %keys;

  foreach my $v (@versions) {
    $version = $v->[2];
    my $s = sections('Latin', $day) or next;
    $keys{$_->[1]} = 1 foreach index_keys($s);
  }
  my (%text, %note);

  foreach my $lang ('Latin', @langs) {
    my $path = elogia_path($lang, $day);
    next unless -e $path;
    my $pool = pool_read($path, $day);

    foreach my $raw (@{$pool->{order}}) {
      (my $k = $raw) =~ s/\]\s*\(.*$//;
      next if $k eq 'Titulus' || $k eq 'Separatio';
      my $t = $pool->{sections}{$raw};
      next unless defined $t && $t =~ /\S/;

      # a note of where the entry is already said settles the two of them
      if ($t =~ m{^\s*\@(?:Martyrologium/\d\d-\d\d)?:(.+?)\s*$}) {
        $note{$k}{$1} = 1;
      } else {
        $text{$k}{$lang} = $t;
      }
    }
  }
  my @k = sort grep { $text{$_} } keys %keys;

  foreach my $i (0 .. $#k) {
    foreach my $j ($i + 1 .. $#k) {
      my ($a, $b) = ($k[$i], $k[$j]);
      next if grep { $text{$b}{$_} } keys %{$text{$a}};    # a book has both
      next if $note{$a}{$b} || $note{$b}{$a};              # a book says so
      (my $na = $a) =~ s/-.*$//;
      (my $nb = $b) =~ s/-.*$//;
      next unless Cognates::cognate($na, $nb);
      my ($la) = sort keys %{$text{$a}};
      my ($lb) = sort keys %{$text{$b}};
      Cognates::set_lexicon($la eq 'Latin' ? $lb : $la);
      next unless grep { Cognates::cognate($na, $_) } Cognates::proper_nouns($text{$a}{$la});
      next unless grep { Cognates::cognate($nb, $_) } Cognates::proper_nouns($text{$b}{$lb});
      $pairs_seen++;
      problem('twins', "$day [$a] [$b]", "one saint, and no book keeps them apart");
    }
  }
}
printf "  %d days\n", scalar(@days);

# -------------------------------------------------------------- 3b. the repeats
#
# The same saint twice in one column.  A key a language has no words of
# its own for is filled from the reader's fallback; if that language's
# book has already named the saint -- inside a longer notice that ran two
# elogia into one line -- the column says him twice, once in its own
# tongue and once in the fallback's.
#
# Asked by the key, because the key is made from the name after the
# honorific.  Asking instead whether every name of the entry appears
# misses the common case of a book writing a rank in lower case: 'Memnon
# the centurion' against 'Memnónis Centurionis'.
print "\nrepeats -- the same saint twice in one column\n";

foreach my $day (@days) {
  my %keys;

  foreach my $v (@versions) {
    $version = $v->[2];
    my $s = sections('Latin', $day) or next;
    $keys{$_->[1]} = 1 foreach index_keys($s);
  }

  # Which keys stand together under one and the same version.  An entry a
  # version words its own way sits beside the plain one in the file but
  # never on the page with it, and two entries that never meet cannot
  # repeat one another.
  my %together;

  foreach my $v (@versions) {
    $version = $v->[2];
    my $s = sections('Latin', $day) or next;
    my @here = map { $_->[1] } index_keys($s);
    foreach my $a (@here) { $together{$a}{$_} = 1 foreach @here }
  }
  my %by;

  foreach my $lang ('Latin', @langs) {
    my $path = elogia_path($lang, $day);
    next unless -e $path;
    my $pool = pool_read($path, $day);

    foreach my $raw (@{$pool->{order}}) {
      (my $k = $raw) =~ s/\]\s*\(.*$//;
      next if $k eq 'Separatio';
      my $t = $pool->{sections}{$raw};
      $by{$lang}{$k} = $t if defined $t && $t =~ /\S/;
    }
  }

  # a name two keys share on one day proves nothing by itself
  my %named;
  foreach my $k (keys %keys) { (my $f = $k) =~ s/-.*$//; $named{lc $f}++ }

  foreach my $lang (@langs) {
    Cognates::set_lexicon($lang);
    my $mine = $by{$lang} || {};

    foreach my $key (sort keys %keys) {
      next if $key eq 'Titulus';
      next if $mine->{$key};

      # and something is actually put there.  Asked of the reader's own
      # chain, which is this language and then its fallback, and not of
      # the tree: the Latin fills every key in the tree and leaks into no
      # vernacular column, so a key only the Latin has prints nothing
      # here and can repeat nothing.  And the fallback fills only what the
      # Latin has words for, so a key the Latin is silent on is not filled.
      next unless $by{Latin}{$key};
      my $ref = $by{$langfb}{$key};
      next unless defined $ref && $ref =~ /\S/;
      my @part = grep { length($_) >= 4 } split /-/, $key;
      next unless @part;
      my @refnames = Cognates::proper_nouns($ref // '');
      my $ambiguous = ($named{lc $part[0]} // 0) > 1;

      foreach my $other (sort keys %$mine) {
        next if $other eq $key;
        next if $other ne 'Titulus' && !$together{$key}{$other};
        my $t = $mine->{$other};
        next if $t =~ /^\s*\@\S+\s*$/;

        # a heading's call for an entry is not words of its own
        $t = join "\n", grep { !/^\s*\@/ } split /\n/, $t;
        next unless $t =~ /\S/;
        my @names = Cognates::proper_nouns($t);
        my @his = grep { length($_) >= 4 } split /-/, $other;

        # Every name the key is made of has to be there, and it must not
        # be the covering entry's own saint answering to it: Barses and
        # Barsimaeus were both bishops of Edessa, and a notice of the one
        # is no repeat of the other.
        next if grep {
          my $p = $_;
          !grep {
            Cognates::cognate($p, $_) && !grep { Cognates::cognate($_, $p) }
              @his
          } @names;
        } @part;

        # A name on its own can be another man of that name -- Maximus
        # answers Maximian, and a day may keep two Peters -- so where the
        # key is one name, or the day names that name twice over, the
        # entry must agree in a second name besides.
        my $shared =
          grep {
            my $r = $_;
            grep { Cognates::cognate($r, $_) } @names
          } @refnames;
        next if (@part == 1 || $ambiguous) && $shared < 2;

        # and it must have swallowed the entry, not merely named the
        # saint in passing: a line holding two elogia runs far longer
        # than the Latin does under the same key
        my $lat = $by{Latin}{$other};
        next if defined $lat && length($t) < 1.4 * length($lat);
        problem('repeats', "$day $lang [$key]", "filled from the fallback, but [$other] already says him");
        last;
      }
    }
  }
}
printf "  %d days\n", scalar(@days);

# --------------------------------------------------------------- 4. the holes
#
# What the reader is left with.  An entry no language has is a line in the
# index that can never come out, and an entry whose text is blank is worse:
# it comes out as an empty line between two elogia.
#
# An entry with no text is not a blank line on the page -- the renderer
# passes over it -- so the fault to look for is an index line that no
# language can answer under any version.  That is dead weight in the
# schema: it orders nothing and shows nothing.
print "\nholes -- what the reader is actually given\n";
my (%alive, %where);
my $blank = 0;

foreach my $day (@days) {
  foreach my $v (@versions) {
    $version = $v->[2];
    my $lat = sections('Latin', $day) or next;

    foreach my $ref (index_keys($lat)) {
      my $key = $ref->[1];
      $where{"$day\0$key"} = 1;

      foreach my $lang ('Latin', @langs) {
        my $s = sections($lang, $day) or next;
        my $t = entry_text($s, $lang, $day, $ref);
        next unless defined $t;
        $alive{"$day\0$key"} = 1 if $t =~ /\S/;
      }
    }

    # a blank line between two elogia would be one the renderer emitted
    # for an entry it had nothing to say for
    foreach my $lang ('Latin', @langs) {
      my @out = martyrologium_elogia($lang, $day);

      foreach my $i (1 .. $#out) {
        next if $out[$i] =~ /\S/;
        $blank++;
        problem('holes', "$day $v->[0] $lang", 'a blank line between entries');
      }
    }
  }
}
my @dead = sort grep { !$alive{$_} } keys %where;
problem('holes', join(' ', split(/\0/, $_)), 'no language has any text for it') foreach @dead;
printf "  %d index entries, %d nothing can render, %d blank lines\n", scalar(keys %where), scalar(@dead), $blank;

# --------------------------------------------------------------- 5a. the shape
#
# What comes out has to read as a martyrology.  The file grammar -- section
# names, index lines, the '=' that escapes a line which would otherwise be
# read as grammar -- belongs to the file and must never reach the page.
print "\nshape -- nothing of the file's grammar reaches the page\n";
my $rendered = 0;

foreach my $day (@days) {
  foreach my $v (@versions) {
    $version = $v->[2];

    foreach my $lang ('Latin', @langs) {
      my @out = martyrologium_elogia($lang, $day);
      $rendered++;

      unless (@out) {

        # a column whose book announces no title has nothing to put down on
        # a day the Latin says nothing on but its title (the 24th of
        # February in a leap year under 1955): the closing line is all
        # there is, and the date is put at the top by the caller
        next if $lang ne 'Latin' && !latin_says_any($day);
        problem('shape', "$day $v->[0] $lang", 'renders nothing at all');
        next;
      }

      foreach my $line (@out) {
        problem('shape', "$day $v->[0] $lang", "section name on the page: $line")
          if $line =~ /^\[[^\]]+\]\s*$/;
        problem('shape', "$day $v->[0] $lang", "index line on the page: $line")
          if $line =~ /^\@/;
        problem('shape', "$day $v->[0] $lang", "unescaped line: $line")
          if $line =~ /^=/;
        problem('shape', "$day $v->[0] $lang", 'conflict marker on the page')
          if $line =~ /^(<<<<<<<|=======|>>>>>>>)/;
      }
    }
  }
}
printf "  %d day-version-language renderings\n", $rendered;

# ---------------------------------------------------------------- 5b. the files
#
# A pool read and written back is the same file.  Anything else means the
# tools cannot be run twice, which is how a stray bracket got into every
# Czech day once already.
print "\nfiles -- the pool is written the way it is read\n";
my $files = 0;

foreach my $lang ('Latin', @langs) {
  foreach my $day (@days) {
    my $path = elogia_path($lang, $day);
    next unless -e $path;
    $files++;
    my $before = do { open(my $fh, '<:raw', $path) or die $!; local $/; <$fh> };
    my $tmp = "$path.audit-tmp";
    pool_write(pool_read($path, $day), $tmp);
    my $after = do { open(my $fh, '<:raw', $tmp) or die $!; local $/; <$fh> };
    unlink $tmp;
    problem('files', "$lang $day", 'does not survive a read and a write')
      if $before ne $after;
  }
}
printf "  %d pool files\n", $files;

printf "\n%s\n", $fail ? "$fail PROBLEMS" : 'all clear';
exit($fail ? 1 : 0);
