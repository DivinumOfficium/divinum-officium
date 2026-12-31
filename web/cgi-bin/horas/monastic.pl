#!/usr/bin/perl
use utf8;

# Name : Laszlo Kiss
# Date : 01-25-08
# horas common files to reconcile tempora & sancti
#use warnings;
#use strict "refs";
#use strict "subs";
use FindBin qw($Bin);
use lib "$Bin/..";

# Defines ScriptFunc attributes.
use DivinumOfficium::Scripting;
my $a = 4;

#*** makeferia()
# generates a name and office for feria
# if there is none
sub makeferia {
  my @nametab = ('Sunday', 'II.', 'III.', 'IV.', 'V.', 'VI.', 'Sabbato');
  my $name = $nametab[$dayofweek];
  if ($dayofweek > 0 && $dayofweek < 6) { $name = "Feria $name"; }
  return $name;
}

#*** psalmi_matutinum_monastic($lang)
# generates the appropriate psalm and lessons
# for the monastic version
sub psalmi_matutinum_monastic {
  my $lang = shift;
  our $psalmnum1 = our $psalmnum2 = -1;    # Psalm 3 as 0

  #** reads the set of antiphons-psalms from the psalterium
  my %psalmi = %{setupstring($lang, 'Psalterium/Psalmi/Psalmi matutinum.txt')};
  my @psalmi = split("\n", $psalmi{"Daym$dayofweek"});

  if ($dayofweek == 5) {                   # replace 92 99
    if ($winner{'Ant Laudes'} || $communetype eq 'ex' && $commune{'Ant Laudes'}) {
      $psalmi[4] =~ s/92!//;
      $psalmi[12] =~ s/.*99!//;
    } else {
      $psalmi[4] =~ s/!75//;
      $psalmi[12] =~ s/99!.*/99/;
    }
  }
  setbuild("Psalterium/Psalmi/Psalmi matutinum monastic", "dayM$dayofweek", 'Psalmi ord');
  $comment = 1;
  my $prefix = translate('Antiphonae', $lang);
  my $name = gettempora('Psalmi Matutinum Monastic');

  #** special Adv - Pasc antiphons for Sundays
  if ($dayofweek == 0 && $name =~ /^(Adv|Pasch)$/i) {
    @psalmi = split("\n", $psalmi{$1 . 'm0'});
    setbuild1("Antiphonas", "Psalmi Dominica special for $1");
  }

  #** special antiphons for not Quad weekdays
  if (($dayofweek > 0 && $dayname[0] !~ /Quad/i) || $winner =~ /Pasc6-0/) {
    my $start = ($dayname[0] =~ /Pasc|Nat[23]\d/i) ? 0 : 8;
    my @p;

    if ($dayname[0] =~ /Pasc/) {
      @p = split("\n", $psalmi{'Daym Pasch'});
    } elsif ($dayname[0] =~ /Nat[23]\d/) {
      @p = split("\n", $psalmi{'Daym Nat'});
    }

    for (my $i = $start; $i < 14; $i++) {
      my $p = $p[$i];
      if ($psalmi[$i] =~ /;;(.*)/s) { $p = ";;$1"; }

      if ($i == 0 || $i == 8) {
        if ($dayname[0] !~ /Nat[23]\d|Pasc0/) {
          $p = alleluia_ant($lang) . $p;
        } else {
          $p = "$p[$i]$p";
        }
      }
      $psalmi[$i] = $p;
    }
    setbuild2("Antiphonas Psalmi weekday special no Quad");
  }

  #** change of versicle for Adv, Quad, Quad5, Pasc
  if ($name && ($winner =~ /^Tempora/ || $name =~ /^(Nat|Epi)$/)) {
    my $i = $dayofweek || 1;
    my $src = 'Psalterium';
    if ($i > 3) { $i -= 3; }
    if ($version =~ /cist/i) { $i = 1; }

    if ($name ne 'Asc') {
      ($psalmi[6], $psalmi[7]) = split("\n", $psalmi{"$name $i Versum"});

      if ($dayofweek == 0) {
        ($psalmi[14], $psalmi[15]) = split("\n", $psalmi{"$name 2 Versum"});
        ($psalmi[17], $psalmi[18]) = split("\n", $psalmi{"$name 3 Versum"});
      }
    } else {
      my %c = (columnsel($lang)) ? %commune : %commune2;
      $src = $commune;
      ($psalmi[6], $psalmi[7]) = split("\n", $c{"Nocturn $i Versum"});

      if ($dayofweek == 0) {
        ($psalmi[14], $psalmi[15]) = split("\n", $c{"Nocturn 2 Versum"});
        ($psalmi[17], $psalmi[18]) = split("\n", $c{"Nocturn 3 Versum"});
      }
    }
    setbuild("$src", "$name $i Versum", 'subst');
  }

  #** CIST: change of versicle for Simplex feast (iij. Lect. et M.)
  if ( $version =~ /Cist/i
    && $winner !~ /^Tempora/
    && $winner{Rule} =~ /3 lectio|(ex|vide) C10/i)
  {
    my %com = columnsel($lang) ? %commune : %commune2;
    ($psalmi[6], $psalmi[7]) = split("\n", $com{"Nocturn 1 Versum"});
    setbuild("$commune", "Nocturn 1 Versum", 'subst');
  }

  #** CIST: change of versicle for Simplex feast (iij. Lect. et M.)
  if ( $version =~ /Cist/i
    && exists($winner{'Nocturn 1 Versum'})
    && $winner{Rule} =~ /3 lectio/i)
  {
    my %wa = (columnsel($lang)) ? %winner : %winner2;
    ($psalmi[6], $psalmi[7]) = split("\n", $wa{"Nocturn 1 Versum"});
    setbuild("$commune", "Nocturn 1 Versum", 'subst');
  }

  if ($month == 12 && $day == 24) {
    if ($dayofweek) {
      ($psalmi[6], $psalmi[7]) = split("\n", $psalmi{"Nat24 Versum"});
    } else {
      ($psalmi[17], $psalmi[18]) = split("\n", $psalmi{"Nat24 Versum"});
    }
    setbuild2('subst: Versus Nat24');
    $comment = 1;
  }

  #** special cantica for quad time
  if (exists($winner{'Cantica'})) {
    my $c = split("\n", $winner{Cantica});
    my $i;
    for ($i = 0; $i < 3; $i++) { $psalmi[$i + 16] = $c[$i]; }
  }

  if (
    (
      (
           ($rank > 4.9 || $votive =~ /C8/)
        || (($rank >= 4 && $version =~ /divino/i) || ($rank >= 2 && $version =~ /trident/i))
      )
      && ($duplex == 3 || $dayname[1] !~ /feria|sabbato|Die.*infra octavam/i)
    )
    && !($dayname[0] =~ /Pasc0/ && $dayofweek > 2)
    && $winner !~ /Pasc6-6|01-05/i
    && !($dayname[1] =~ /infra.*Nativitatis/i && $dayofweek && $version !~ /196/)
  ) {
    #** get proper Ant Matutinum for II. and I. class feasts unless it's Wednesday thru Saturday of the Easter Octave
    my ($w, $c) = getantmatutinum($lang);

    if ($w) {
      @psalmi = @$w;
      $comment = $c;
      $prefix .= ' ' . translate('et Psalmi', $lang);
    }

    if ($dayname[0] =~ /Pasc[1-6]/i && $votive !~ /C9|C12/ && ($version !~ /Praedicatorum/ || $winner =~ /Tempora/)) {
      @psalmi = ant_matutinum_paschal(\@psalmi, $lang, length($w));
    }

    if ($rule =~ /Ant Matutinum ([0-9]+) special/i) {
      my $ind = $1;
      my %wa = (columnsel($lang)) ? %winner : %winner2;
      my $wa = $wa{"Ant Matutinum $ind"};

      if ($wa) {
        if ($ind == 12 && $dayname[0] =~ /Pasc/i) {

          # Special case for transferred Annuniciation in T.P.
          $psalmi[8] =~ s/^.*?;;/$wa;;/;
        } else {
          $psalmi[$ind] =~ s/^.*?;;/$wa;;/;
        }
      }
    }
    setbuild1("Antiphonas et Psalmi", "ex Proprium aut Communem");
  } elsif (
    (
      $dayname[1] =~ /(?:Die|Feria|Sabbato).*infra octavam|post Octavam Asc|Quattuor Temporum Pent/i
      || ($dayname[1] =~ /in Vigilia (?:Pent|Epi)/i && $version !~ /196/)

    )
    && !($dayname[0] =~ /Pasc0/ && ($dayofweek > 2 && $version !~ /Cist/i))
  ) {

    if (exists($winner{'Ant Matutinum'})) {
      my ($w, $c) = getantmatutinum($lang);
      my @p = @$w;

      @psalmi = map {
        my ($t, $junk) = split(/;;/, $p[$_]);
        my ($junk, $n) = split(/;;/, $psalmi[$_]);
        $n ? "$t;;$n" : "$t";
      } 0 .. $#psalmi;

      # CIST: on Monday, Psalm 36 is divided and the Ant. can't be placed inbetween.
      # Similar on Thursday.
      if ($version =~ /Cist/i && $dayname[0] !~ /Pasc/ && ($dayofweek == 1 || $dayofweek == 4)) {
        my ($t, $n) = split(/;;/, $psalmi[4]);
        $psalmi[4] = ";;$n";
        $psalmi[5] = "$t$psalmi[5]";
      }
      setbuild1("Antiphonas", "per Octavam cum Psalmis de Feria");
    }
  }
  setcomment($label, 'Source', $comment, $lang, $prefix);

  if ($lang =~ /gabc/i) {
    my $psalmTone = '';

    foreach my $psalmline (@psalmi) {
      if ($psalmline =~ /[VR]\/?\./) {

        #skip over Versicles
        $psalmTone = '';
        next;
      }

      my @a = split(';;', $psalmline);    # Retrieve psalmtone given behind second ';;'

      $psalmTone = chompd($a[2]) if (@a > 2);    # Update psalmtone if present

      my $ant0 = chompd($a[0]);                  # Retrieve Antiphon
      my $psalm0 = chompd($a[1]);                # Retrieve Psalms

      if ($psalmTone) {
        my @psalm0 = split(';', $psalm0);        # Split multiple Psalms

        foreach my $ps0 (@psalm0) {
          $ps0 = "'$ps0,$psalmTone'";            # combine psalm tone with all psalms
        }
        $psalm0 = join(';', @psalm0);
      }

      $psalmline = "$ant0;;$psalm0";    # Recombine antiphone line
    }
  }
  nocturn(1, $lang, \@psalmi, (0 .. 7));

  my $seasonal_rank = $winner{Rank};

  if ($lang1 ne 'Latin' && $version =~ /1617/ && $dayname[0] =~ /Pasc[1-6]/i && $winner =~ /Tempora/i) {
    $seasonal_rank = setupstring("Latin", $winner)->{Rank};
  }

  if (
    (
      $rule =~ /12 lectiones/ || ((($rank >= 4 && $version =~ /divino/i) || ($rank >= 2 && $version =~ /trident/i))
        && $dayname[1] !~ /feria|sabbato|infra octavam/i
        && $rule !~ /3 lectiones/i)
    )
    && !($dayofweek > 0 && $winner{Rank} =~ /Dominica (?!infra.*(?:Nat|Epi))/i)
  ) {
    lectiones(1, $lang);    # first Nocturn of 4 lessons (
  } elsif ($dayname[0] =~ /(Pasc[1-6]|Pent)/i
    && monthday($day, $month, $year, ($version =~ /196/) + 0, 0) !~ /^11[1-5]\-/
    && $seasonal_rank !~ /vigil|quat(t?)uor|infra octavam|post octavam asc|Dominica/i
    && ($winner{Rank} !~ /secunda.*roga/i || $version =~ /196/)
    && $rule !~ /3 lectiones/)
  {
    # from Low Sunday till the first Sunday of November, unless there is a Homily,
    # i.e., outside Ascensiontide and Rogation Monday (pre-55), Pentecost, Vigils, Ember days and Octaves:
    # The change from "summer" to "winter" matins (pre- and post-1960) is tied to the 1st Sunday of November not All Saints' Day.
    # The previous elsif made a mistake and referred to non-existing scriptura of the last week of October
    if (initiarule($month, $day, $year)) {
      lectiones(0, $lang);
      setbuild2("Lectionis de Scriptura Dominicæ omissa");
    } elsif ($winner =~ /Tempora/i
      || !(exists($winner{Lectio94}) || exists($winner{Lectio93}) || exists($winner{Lectio4})))
    {
      # on a ferial day in "Summer", we have just a Lectio brevis

      brevis_monastic($lang);
      setbuild2("Lectio brevis");
    } elsif (exists($winner{Lectio94}) || exists($winner{Lectio93}) || exists($winner{Lectio4})) {

      # on a III. class feast in "Summer", we have the contracted Saint's legend
      legend_monastic($lang);
      setbuild2("Lectio unica de Sancto");
    }
    push(@s, "\n");
  } elsif ($dayname[0] =~ /(Pasc[0-7]|Pent)/i
    && $winner{Rank} !~ /quat(t?)uor.*(Adv|Quad)|Dominica/i
    && $rule !~ /(3|12) lectiones/
    && $version =~ /Cist/i
    && ($winner =~ /Tempora/i || $winner{Rank} =~ /Vigil|infra Oct/i))
  {
    # CIST: days within Octaves and Vigils need Lectio brevis + R.br. as well
    brevis_monastic($lang);
    push(@s, "\n");
    setbuild2("Lectio Brevis de Feria (Rubrica Cisterciensis)");
  } else {
    lectiones(0, $lang);

    # the Absolutio and the Benedictions are taken depending on the day of the week;
  }
  $psalmi[14] = $psalmi[15] = ''
    if (
      (
        $rule !~ /12 lectiones/ && !(
             (($rank >= 4 && $version =~ /divino/i) || ($rank >= 2 && $version =~ /trident/i))
          && $dayname[1] !~ /feria|sabbato|infra octavam/i
          && $rule !~ /3 lectiones/i
        )
      )
      || ($dayofweek > 0 && $winner{Rank} =~ /Dominica (?!infra.*(?:Nat|Epi))/i)
    );
  nocturn(2, $lang, \@psalmi, (8 .. 15));

  # In case of Matins of 3 nocturns with 12 lessons:
  if (
    (
      $rule =~ /12 lectiones/ || ((($rank >= 4 && $version =~ /divino/i) || ($rank >= 2 && $version =~ /trident/i))
        && $dayname[1] !~ /feria|sabbato|infra octavam/i
        && $rule !~ /3 lectiones/i)
    )
    && !($dayofweek > 0 && $winner{Rank} =~ /Dominica (?!infra.*(?:Nat|Epi))/i)
  ) {
    lectiones(2, $lang);    # lessons 5 – 8

    # Tenebrae office:
    # commented out tenebre is Roman Matutinum
    # if (($dayname[0] eq "Quad6") && ($dayofweek > 3))  {
    #   for (16..18) { antetpsalm_mm($psalmi[$_], $_); }
    #   antetpsalm_mm('', -2);
    #   push(@s, $psalmi[19], $psalmi[20], "\n");
    #   lectiones(3, $lang);
    #   return;
    # }

    # Prepare 3rd nocturn canticles (sub una antiphona)
    my ($ant, $p) = split(/;;/, $psalmi[16]);
    my %w = (columnsel($lang)) ? %winner : %winner2;
    my %com = (columnsel($lang)) ? %commune : %commune2;

    if (exists($w{'Ant Matutinum 3N'}) || exists($com{'Ant Matutinum 3N'})) {
      my @t = split("\n", $w{'Ant Matutinum 3N'} || $com{'Ant Matutinum 3N'});
      for (my $i = 0; $i <= $#t; $i++) { $psalmi[16 + $i] = $t[$i]; }
      my ($p1);
      ($ant, $p1) = split(/;;/, $psalmi[16]);
      $p = $p1 || $p;
    }
    $p =~ s/[\(\-]/\,/g;
    $p =~ s/\)//g;

    postprocess_ant($ant, $lang);

    $psalmi[16] = $ant . ';;' . $p;

    nocturn(3, $lang, \@psalmi, (16 .. 18));
    lectiones(3, $lang);    # Homily with responsories #9-#12

    push(@s, lectioE($lang), "R. " . translate("Amen", $lang), "_", "\$Te decet");

    return;
  }

  # end 2nd nocturn in ferial office
  my ($w, $c) = getproprium('MM Capitulum', $lang, 0);

  if (!$w && $commune) {
    my %c = (columnsel($lang)) ? %commune : %commune2;
    $w = $c{"MM Capitulum"};
  }

  if (!$w) {
    my $name = gettempora('MM Capitulum');
    my %s = %{setupstring($lang, 'Psalterium/Special/Matutinum Special.txt')};
    $w = $s{"MM Capitulum$name"};
  }
  postprocess_vr($w, $lang) if ($dayname[0] =~ /Pasc/);
  push(@s, "!!Capitulum", $w, "\n");    # print Capitulum, V.R.
}

#*** monastic_lectio3($w, $lang)
# return the legend if appropriate
sub monastic_lectio3 {
  my $w = shift;
  my $lang = shift;

  if ( $winner !~ /Sancti/i
    || exists($winner{Lectio3})
    || $rank >= 4
    || $rule =~ /(9|12) lectio/i
    || $rule =~ /Lectio1 tempora/)
  {
    return $w;
  }
  my %w = (columnsel($lang)) ? %winner : %winner2;
  if (exists($w{Lectio94})) { return $w{Lectio94}; }
  if (exists($w{Lectio4})) { return $w{Lectio4}; }
  return $w;
}

#*** absolutio_benedictio($lang)
sub absolutio_benedictio {
  my $lang = shift;

  my @a;
  my ($abs, $ben);

  if ($commune =~ /C10/) {
    my %m = (columnsel($lang)) ? %commune : %commune2;
    @a = split("\n", $m{Benedictio});
    $abs = $a[0];
    $ben = $a[3];
    setbuild2('Special benedictio B.M.V.');
  } else {
    my %ben = %{setupstring($lang, 'Psalterium/Benedictions.txt')};
    my $i = dayofweek2i();
    my %w = (columnsel($lang)) ? %winner : %winner2;
    my @abs = split(/\n/, $ben{Absolutiones});

    @a = split(/\n/, $ben{"Nocturn $i"});

    $abs = $abs[dayofweek2i() - 1];
    $ben = $a[3 - ($i == 3)];

    # CIST: proper Benedictions on summer Ferias
    if ($dayofweek != 0 && $version =~ /Cist/i) {
      my @ben_feria = split("\n", $ben{Feria});
      $ben = $ben_feria[$dayofweek - 1];
    }

    # CIST: some days have their proper Benedictio
    if (exists($w{Benedictio}) && $version =~ /Cist/i) {
      $ben = $w{Benedictio};
      setbuild2('Benedictio ex proprio');
    }
  }

  push(@s, "\$rubrica Pater secreto") unless $version =~ /Cist/i;
  push(@s, "\$Pater noster Et") unless $version =~ /Cist/i;
  push(@s, "Absolutio. $abs", '$Amen', "\n") unless $version =~ /Cist/i;
  push(@s, prayer('Jube domne', $lang));
  push(@s, "Benedictio. $ben", '$Amen', '_');
}

#*** legend_monastic($lang)
sub legend_monastic {
  my $lang = shift;

  #1 lesson
  absolutio_benedictio($lang);
  my %w = (columnsel($lang)) ? %winner : %winner2;
  my $str;

  if (exists($w{Lectio94}) || exists($w{Lectio93})) {
    $str = $w{Lectio94} || $w{Lectio93};
  } else {
    $str = $w{Lectio4};
    if (exists($w{Lectio5}) && $w{Lectio5} !~ /!/) { $str .= $w{Lectio5} . $w{Lectio6}; }
  }

  $str =~ s/&teDeum\s*//;
  $str =~ s/^(?=\p{Letter})/v. /;
  push(@s, '#Lectio unica', $str, '$Tu autem', '_');

  my $resp = '';

  if (exists($w{Responsory1})) {
    $resp = $w{Responsory1};
  } else {
    my %c = (columnsel($lang)) ? %commune : %commune2;

    if (exists($c{Responsory1})) {
      $resp = $c{Responsory1};
    } else {
      $resp = "Responsory for ne lesson not found!";
    }
  }
  $resp = responsory_gloria($resp, 3, $lang);
  matins_lectio_responsory_alleluia($resp, $lang) if alleluia_required($dayname[0], $votive);
  push(@s, $resp);
}

#*** brevis_monstic($lang)
sub brevis_monastic {
  my $lang = shift;
  absolutio_benedictio($lang);
  my $lectio;
  my %w = columnsel($lang) ? %winner : %winner2;

  if ($version =~ /Cist/i && $w{"MM LB"}) {
    $lectio = $w{"MM LB"};
  } elsif ($commune =~ /C10/) {
    my %c = (columnsel($lang)) ? %commune : %commune2;
    my $name = getC10readingname();
    my @resp = split(/\n/, $c{'Responsory3'});

    if ($dayname[0] =~ /Pasc/i) {
      ensure_single_alleluia(\$resp[1], $lang);
      ensure_single_alleluia(\$resp[-1], $lang);
    }
    $lectio = join("\n", $c{$name} =~ s/.teDeum//r, "\$Tu autem\n_", @resp);
    setbuild2("Mariae $name");
  } elsif ($commune && $commune !~ /C\d/) {
    my %c = (columnsel($lang)) ? %commune : %commune2;
    $lectio = $c{"MM LB"};
  } else {
    my %b = %{setupstring($lang, 'Psalterium/Special/Matutinum Special.txt')};
    $lectio = $b{"MM LB" . (($dayname[0] =~ /Pasc/) ? " Pasch" : $dayofweek)};
  }
  $lectio =~ s/&Gloria1?/&Gloria1/;
  $lectio =~ s/&Gloria.*//s if $version =~ /Cist/i;

  # In Cistercian books, the asterisks in R.br. are always red
  $lectio =~ s{(R\..*)\*}{$1<FONT COLOR="RED">*</FONT>}g if $version =~ /Cist/i;

  if ($lectio) { $lectio = "#Lectio brevis\n$lectio" }
  push(@s, $lectio);
}

sub lectioE {

  my $lang = shift;

  my @e;
  my %w = columnsel($lang) ? %winner : %winner2;
  my %com = columnsel($lang) ? %commune : %commune2;
  my $win = $winner;
  my $lg = $lang;
  my $evang = "Evangelium";

  if ($rule =~ qr/in 3 Nocturno Lectiones ex Commune in (\d+) loco/i) {
    $evang .= " in $1 loco" if $1 > 1;
  }

  $win =~ s/(?:M|OP|Cist)//g;    # no M or OP folder in missa
  $lg =~ s/\-.*//;
  my %missa = %{setupstring("../missa/$lg", $win)};

  if (exists($w{Evangelium})) {    #** get evangelium from Winner
    @e = split("\n", $w{Evangelium});
  } elsif (exists($missa{Evangelium})) {    #** get evangelium from missa
    @e = split("\n", $missa{Evangelium});
  } elsif (exists($com{$evang})) {          #** get evangelium in ? loco from Common
    @e = split("\n", $com{$evang});
  } elsif (exists($com{Evangelium})) {      #** get evangelium from Common
    @e = split("\n", $com{Evangelium});
  }

  if (!$e[0] || $e[0] =~ s/^@//) {

    # if the Evangelium is missing in the Sanctoral or is just a cross-reference
    my ($wref, $s) = split(/:/, $e[0]);

    if ($wref) {
      $wref .= '.txt';
    } else {
      $wref = $winner;
    }
    $s ||= 'Evangelium';
    my %wref = %{setupstring($lang, $wref)};
    $wref =~ s/(?:M|OP)//g;    # there is no corresponding folder in missa for M or OP
    my %mref = %{setupstring("../missa/$lg", $wref)};

    if (exists($wref{$s})) {    #** get evangelium from Winner
      @e = split("\n", $wref{$s});
    } elsif (exists($mref{$s})) {    #** get evangelium from missa
      @e = split("\n", $mref{$s});
    } else {

      # Try the proper of the feast or its common only after normal lookup failed.
      my %sources = (
        'SanctiM/08-22t.txt' => ['Sancti/07-29', 1],
        'SanctiM/12-15.txt' => ['Sancti/12-08', 1],
        'SanctiM/07-01t.txt' => ['Sancti/06-24', 1],
        'SanctiM/09-15t.txt' => ['Sancti/09-08', 1],
        'SanctiCist/06-29.txt' => ['Commune/Coronatio', 1],
        'SanctiCist/08-27Coct.txt' => ['Commune/C4a'],
        'SanctiOP/04-24OP.txt' =>
          [$lang eq 'Latin' ? 'Sancti/aliquibus locis/Quadp3-5-SpinisDNJC' : 'SanctiCist/08-11C'],
        'SanctiOP/11-12OP.txt' => ['CommuneM/C5b', 0, 'Evangelium in 3 loco'],
        'SanctiOP/12-25.txt' => ['Sancti/12-25m3', 1],
      );

      if ($version =~ /Monastic Tridentinum 1617/) {
        $sources{$_} = ['Commune/C2p'] for qw(SanctiM/04-23.txt SanctiM/04-29.txt Sancti/05-07.txt);
      }

      if (my $source = $sources{$winner}) {
        my ($path, $mass, $section) = @$source;
        my $book = setupstring($mass ? "../missa/$lg" : $lang, "$path.txt");
        my $text = $book->{$section || 'Evangelium'};
        @e = split("\n", $text) if $text && $text !~ /^@/;
      }

      # Add empty Gospel to avoid formatting issues
      @e = ('Sequéntia ++ sancti Evangélii secúndum /:...:/', '!...', 'In illo témpore: /:...:/')
        unless @e > 2 && $e[0] !~ /^@/;
    }
  }

  my $begin = shift @e;    # take first line
                           # The French missal sometimes retains the Latin heading.

  if ( $lang eq 'Francais'
    && $begin =~
    /(?:sec[uú]ndum|selon(?: saint)?)\s+(Matth[æǽ]um|Matthaeum|Matthieu|[IJ]o[aá]nnem|Jean|Lucam|Luc|Marcum|Marc)\.?\s*P?\s*$/i
  ) {
    my $name = $1;
    my $author = $name =~ /^Matt/i ? 'Matthieu' : $name =~ /^[IJ]/i ? 'Jean' : $name =~ /^Luc/i ? 'Luc' : 'Marc';

    if ($version =~ /Praedicatorum/) {
      $begin = "Selon saint $author";
    } elsif ($begin =~ /^(?:Sequ[eé]ntia|In[ií]tium)\s*\+*\s*sancti Evang[eé]lii/i) {
      my $kind = $begin =~ /^In/i ? 'Commencement' : 'Suite';
      $begin = "$kind ++ du saint Évangile selon saint $author";
    }
  }
  $begin .= "\n" . shift(@e);    # add sigil

  if ($version =~ /^Monastic/) {
    $begin =~ s/\++/++/;         # correct crosses
    $begin .= "\nR. " . translate("Gloria tibi Domine", $lang);
  } elsif ($begin !~ /^Selon saint /) {    # Ordo Praedicatorum: take to last words ex. 'Secundum Joannem'
    $begin =~ s/.*\s+(\p{Letter}+.?)\s+(\p{Letter}+)\.?\s*$/\1 \2/m;
  }

  @e = grep { !/^!/ } @e;                  # remove rubrics
  $e[0] =~ s/^(v. )?/v. /;                 # add initial to text

  if ($version =~ /Praedicatorum/) {       # cut on ¶ mark
    $e[0] =~ s/\s*¶.*//s;
  } else {                                 # remove ¶ mark
    $e[0] =~ s/\s*¶//s;
  }

  # In the CIST version, before the Gospel reading, there is a Dominus vobiscum dialog
  if ($version =~ /Cist/i) {
    join("\n", Dominus_vobiscum($lang), "\n", "v. $begin", join(' ', @e));
  } else {
    join("\n", "v. $begin", join(' ', @e));
  }
}

sub lectioE_required {
  our $dayname;
  $dayname[1] !~ /Feria|octavam|vigil|in albis/i || our $winner =~ /Quadp3-3|Quad6-4|12-24|11-02/;
}

#*** sub regula_vel_lectio_evangeli
# for Ordo Praedicatorum
sub regula_vel_evangelium {
  my $lang = shift;

  my @output = (prayer('Jube domne', $lang));
  my %r = %{setupstring($lang, 'Regula/OrdoPraedicatorum.txt')};

  if (lectioE_required()) {
    my $b = prayer('Divinum auxilium', $lang);
    my @b = split /\n/, $b;
    push @output, $b[0], '$Amen';
    push @output, lectioE($lang);
  } else {
    push @output, $r{Benedictio}, '$Amen';
    push @output, "v. $r{our $dayofweek}";
  }

  push @output, '$Tu autem', $r{'Finita lectione'};
  join("\n", @output);
}

#*** regula($lang)
#returns the text of the Regula for the day
sub regula {
  my $lang = shift;
  return regula_vel_evangelium($lang) if $version =~ /Ordo Praedicatorum/i;

  my @a;
  my $t = prayer('benedictio Prima', $lang) . "\n";
  my $d = $day;
  my $l = leapyear($year);

  if ($month == 2 && $day >= 24 && !$l) { $d++; }
  $fname = sprintf("%02i-%02i", $month, $d);

  if (!-e "$datafolder/Latin/Regula/$fname.txt") {
    if (@a = grep(/$fname/o, do_read("$datafolder/Latin/Regula/Regulatable.txt"))) {
      $fname = substr($a[0], 0, 5);
    } else {
      return $t;
    }
  }

  $fname = checkfile($lang, "Regula/$fname.txt");
  @a = do_read($fname);
  my $title = shift(@a);
  for (@a) { s/^$/_/; }
  $title =~ s/.*#/v. /;
  unshift(@a, $title);
  $t .= join("\n", @a);

  if ($month == 2 && $day == 23 && !$l) {
    $fname = checkfile($lang, "Regula/02-24.txt");
    @a = do_read($fname);
    shift(@a);
    for (@a) { s/^$/_/; }
    $t .= join("\n", @a);
  }

  $t .= "\n\$Tu autem";
  $t .= "\n_\n\$rubrica Regula\n";
  return $t;
}
