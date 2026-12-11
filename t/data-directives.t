use strict;
use warnings;
use utf8;

use Encode qw(decode);
use File::Find;
use Unicode::Normalize qw(NFC NFD);
use Test2::V0;

# The data files under web/www are also a small programming language: section
# names, conditionals, @-references, $-prayer names and rank lines are matched
# literally by the code. Bulk spelling passes have repeatedly added accents to
# them, which silently changes or breaks the Office (see AGENTS.md). These
# checks catch that kind of damage; they don't check the liturgical text.
#
# Run from the top of the repository: prove -r -I web/cgi-bin/ t

my $max_reported = 20;

# An acute accent, the mark added by accenting passes.
sub accented { NFD(shift) =~ /\x{301}/ }

# Stopwords that begin a conditional; see SetupString.pl.
my $conditional = qr/\(\s*(?:sed|vero|atque|attamen|si|deinde)\b[^)]*\)/i;

my %problems;

sub problem {
  my ($check, $file, $line_number, $line) = @_;
  push @{$problems{$check}}, "$file:$line_number: $line";
}

my @files;
find(
  {
    no_chdir => 1,
    wanted => sub { push @files, $_ if /\.txt\z/ && -f },
  },
  'web/www/horas',
  'web/www/missa',
);
@files = sort @files;
ok(scalar @files, 'found the data files') or diag('Run the tests from the top of the repository.');

for my $file (@files) {
  my $latin = $file =~ m{^web/www/(?:horas|missa)/Latin(?:-Bea)?/};

  open my $fh, '<:raw', $file or die "$file: $!";
  my $raw = do { local $/; <$fh> };
  close $fh;
  my $text = eval { decode('UTF-8', $raw, Encode::FB_CROAK) };

  if (!defined $text) {
    problem('utf8', $file, 0, 'not valid UTF-8');
    next;
  }
  problem('nfc', $file, 0, 'not in Unicode NFC') if $latin && NFC($text) ne $text;

  my $section = '';
  my $line_number = 0;

  for my $line (split /\r?\n/, $text) {
    $line_number++;

    # Conditionals, alone on a line or after a section name, in every language.
    while ($line =~ /^\s*(?:\[[^\]]*\]\s*)?($conditional)/g) {
      problem('conditional', $file, $line_number, $line) if accented($1);
    }

    if ($line =~ /^\[([^\]]*)\]/) {
      $section = $1;
      problem('section', $file, $line_number, $line) if $latin && accented($section);
      next;
    }
    next unless $latin;

    if ($line =~ /^@([^:]*(?::[^:]*)?)/) {
      problem('reference', $file, $line_number, $line) if accented($1);
    } elsif ($line =~ /^\$(.*)/) {
      problem('prayer', $file, $line_number, $line) if accented($1);
    } elsif ($section eq 'Rank' && $line =~ /;;/) {
      my ($name, $class, $rank) = split /;;/, $line;
      problem('rank', $file, $line_number, $line)
        if accented($name) || accented($class // '') || (defined $rank && $rank !~ /^\s*\d+(?:\.\d+)?\s*\z/);
    }
  }
}

my %descriptions = (
  utf8 => 'data files are valid UTF-8',
  nfc => 'Latin data files are in Unicode NFC',
  conditional => 'conditionals have no accents',
  section => 'Latin section names have no accents',
  reference => 'the file and section in Latin @-references have no accents',
  prayer => 'prayer names after $ in Latin files have no accents',
  rank => 'Latin rank lines have no accents in the name and class, and a numeric rank',
);

for my $check (qw(utf8 nfc conditional section reference prayer rank)) {
  my $found = $problems{$check} || [];
  ok(!@$found, $descriptions{$check}) or do {
    diag($_) for grep {defined} @$found[0 .. $max_reported - 1];
    diag('... and ' . (@$found - $max_reported) . ' more') if @$found > $max_reported;
  };
}

done_testing;
