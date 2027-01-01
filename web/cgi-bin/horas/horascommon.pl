#!/usr/bin/perl
use utf8;

# Name : Laszlo Kiss
# Date : 01-25-08
# horas common files to reconcile tempora & sancti also for missa
# use warnings;
# use strict;
use FindBin qw($Bin);
use lib "$Bin/..";
use DivinumOfficium::Scripting qw(dispatch_script_function parse_script_arguments);
use DivinumOfficium::Date qw(getweek leapyear geteaster get_sday nextday day_of_week monthday);
use DivinumOfficium::Directorium qw(get_from_directorium transfered );

sub error {
  my $t = shift;
  our $error .= "= $t =<br/>";
}

sub occurrence {

  # sort out occurence for the day or the next day in case of $tomorrow
  my ($day, $month, $year, $version, $dioecesis, $tomorrow) = @_;

  # globals readonly
  our ($testmode, $hora, $missa, $caller, $datafolder, $lang2);

  # globals set/mod here
  our ($winner, $rank, $commemoratio, $comrank, $commune, $communetype);
  our ($tname, $sname, $sanctoraloffice);
  our (@trank, @srank, @commemoentries);
  our (%tempora, %saint);
  our ($initia, $scriptura, $laudesonly, $commemorated);
  our $transfervigil = '';
  our ($vespera, $cvespera);
  our ($tvesp, $svesp, $dayofweek);
  our ($C10);
  our (@dayname, @tomorrowname);

  # locals only
  my $trank = '';
  my $srank = '';
  my $transfer;
  my $permTransfer;
  my $tempTransfer;
  my $transfered;

  # Get the respective strings for Sanctoral office and Transfers
  my $sday = '';
  my $tday = '';
  my $sfile = '';
  my $tfile = '';
  my $weekname = '';

  if ($tomorrow) {
    $sday = nextday($month, $day, $year);
    $tomorrowname[0] = $weekname = getweek($day, $month, $year, 1);
    $dayofweek = (day_of_week($day, $month, $year) + 1) % 7;    # 0 = Sunday, 1 = Mpnday, etc.
  } else {
    $sday = get_sday($month, $day, $year);                      # get office string mm-dd for Sanctoral office
    $weekname = $dayname[0];
    $dayofweek = day_of_week($day, $month, $year);              # 0 = Sunday, 1 = Mpnday, etc.
  }

  my @officename = ($weekname, '', '');

  # look for permanent Transfers assigned to the day of the year
  # For local calendars, these entries supersede the Calendarium Generale
  $permTransfer = get_from_directorium('tempora', $version, $sday, 0, $dioecesis);
  $permTransfer =~ s/;;.*//;    # strip dioecesis flag and discard

  if ($permTransfer =~ s/::([a-g])//) {

    my $litdom = $1;
    my @easter = geteaster($year);
    my $easter = $easter[1] * 100 + $easter[0];

    my $letter = ($easter - 319 + ($easter[1] == 4 ? 1 : 0)) % 7;
    my @letters = ('a', 'b', 'c', 'd', 'e', 'f', 'g');

    if (leapyear($year) && $sday =~ /^(?:01|02-[01]|02-2[01239])/) {
      $permTransfer = '' unless $litdom =~ $letters[$letter - 6];
    } else {
      $permTransfer = '' unless $litdom =~ $letters[$letter];
    }

  }
  my @permTransfer = split("~", $permTransfer);

  foreach $permTransfer (@permTransfer) {
    if ($permTransfer) {
      if ($permTransfer !~ /tempora/i) {
        $permTransfer = subdirname('Sancti', $version) . "$permTransfer";    # add path to Sancti folder if necessary
      } elsif ($version =~ /monastic/i) {
        $permTransfer = subdirname('Tempora', $version) . ($permTransfer =~ s/Tempora[^\/]\///r);
      }
    }
  }
  $permTransfer = shift @permTransfer;

  # get annual transfers if applicable depending on the day of Easter
  my $transfers = get_from_directorium('transfer', $version, $sday, $year, $dioecesis);
  $transfers =~ s/;;(.*)//;    # strip dioecesis flag
  my $transferSource = $1;     # and safe it for later
  my @transfers = split("~", $transfers);

  if ($transfers) {
    foreach my $tr (@transfers) {
      if ($tr) {
        if ($tr !~ /tempora/i) {
          $tr = subdirname('Sancti', $version) . "$tr";    # add path to Sancti folder if necessary
        } else {
          $tr = subdirname('Tempora', $version) . ($tr =~ s/Tempora\///r);
        }
      }
    }

    # Discard local permanent transfer only if local annual transfer
    # but keep the former if general transfer only
    if ($transferSource) {
      $permTransfer = '';
      @permTransfer = ();
    }

    # handle the case of a transferred vigil which does not have its own file "mm-ddv"
    if ($transfers[0] =~ /v$/ && !(-e "$datafolder/Latin/$transfers[0].txt")) {
      unless (leapyear($year) && $transfers[0] =~ /02-23v/) {
        $transfervigil = shift @transfers;
        $transfervigil =~ s/v$/\.txt/;
      }
      $transfer = '';
    } else {
      $transfer = shift @transfers;
    }
  }

  if ($testmode eq 'Sanctoral') {
    $tfile = 'none';
  } else {

    #handle Temporal
    $tday = subdirname('Tempora', $version) . "$weekname" . (($weekname !~ /Nat/i) ? "-$dayofweek" : "");

    # look for permanent Transfers assigned to the Temporal,
    # in General: most prominently the Ferias in the Octaves of S. Joseph, Corpus Christi, Ssmi Cordis
    # in local calendars: Feasts like SSmi Spineæ etc.
    $tempTransfer = get_from_directorium('transfer', $version, $tday, $year, $dioecesis)
      || get_from_directorium('tempora', $version, $tday, 0, $dioecesis);
    $tempTransfer =~ s/;;.*//;    # strip dioecesis flag and discard

    if ($tempTransfer =~ /\~/) {
      my @tr = split('~', $tempTransfer);
      $tempTransfer = shift @tr;
      $tday = shift @tr if $tr[0] =~ /Tempora/i;
      @transfers = @transfers || @tr;
    }

    $tfile = $tempTransfer =~ /Tempora/i ? $tempTransfer : $tday;

    if ($permTransfer && $permTransfer =~ /tempora/i && !transfered($permTransfer, $year, $version)) {

      # in case a Temporal office has been transfered by means of assigning it to a specific day of the year
      # (faj-munich: should be obsolte?)
      $tfile = $permTransfer;
    } elsif ($transfer =~ /tempora/i) {

      # also if in that specific year depending on the day of Easter
      $tfile = $transfer;
      $transfer = shift @transfers;
    } elsif (transfered($tfile, $year, $version)) {

      # if the Office has been transfered away from its original
      $transfered = $tfile;
      $tfile = '';
    }

    if ($tfile && (checklatinfile(\$tfile) || $weekname =~ /Epi0/i)) {
      $tname = "$tfile.txt";

      if ($tomorrow) {
        $tvesp = 1;
        %tempora = %{officestring('Latin', $tname, 1)};
        $trank = $tempora{Rank};
      } else {
        $tvesp = $hora =~ /(Vespera|Completorium)/i ? 3 : 2;
        %tempora = %{officestring('Latin', $tname)};
        $trank = $tempora{Rank};
        $initia = ($weekname !~ /Nat/i || $version !~ /Trident/i) && ($tempora{Lectio1} =~ /!.*? 1\:1\-/) ? 1 : 0;
      }
      @trank = split(";;", $trank);

    } else {

      # If there is no Temporal file and we're not in Epiphany tide and there is no transfered temporal for the following day by day of Easter
      $trank = '';
      %tempora = {};
      $tname = '';
      @trank = ();
    }
  }

  if ($testmode eq 'Temporal') {
    $sfile = 'none';
  } else {

    #handle Sanctoral
    my $kalentries = get_from_directorium('kalendar', $version, $sday);
    @commemoentries = split("~", $kalentries);

    foreach $kalentry (@commemoentries) {
      if ($kalentry) {
        if ($kalentry !~ /tempora/i) {
          $kalentry = subdirname('Sancti', $version) . "$kalentry";
        }    # add path to Sancti folder if necessary
        else {
          $kalentry = subdirname('Tempora', $version) . ($kalentry =~ s/Tempora\///r);
        }
      }
    }

    $sfile = shift @commemoentries;    # get the filename for the Sanctoral office from the Kalendarium

    if ($permTransfer && $permTransfer =~ /Sancti/ && !transfered($permTransfer, $year, $version, $dioecesis)) {
      $sfile = $permTransfer;
      @commemoentries = @permTransfer;
    } elsif ($transfer =~ /Sancti/) {
      $sfile = $transfer;
      @commemoentries = @transfers;
    } elsif ($sfile && transfered($sfile, $year, $version, $dioecesis)) {
      $transfered = $sfile;
      $sfile = '';
    }

    # prevent duplicate vigil of St. Mathias in leap years
    if (($day == 23 || $day == 22) && $month == 2 && leapyear($year)) {
      $sfile = (($sfile =~ /02-23o/) ? '' : ($sfile =~ /02-23/) ? subdirname('Sancti', $version) . '02-23r' : $sfile);
      @commemoentries = grep { $_ !~ /02-23o/ } @commemoentries;
    }

    if ($sfile && checklatinfile(\$sfile) || $tempTransfer !~ /Tempora/) {
      if ($sfile) {
        $sname = "$sfile.txt";
        if ($caller && $hora =~ /(Matutinum|Laudes)/i) { $sname =~ s/11-02t/11-02/; }    # special for All Souls day

        %saint = %{setupstring('Latin', $sname)};
        $srank = $saint{Rank};
        @srank = split(";;", $srank);
      } else {
        %saint = ();
        $srank = '';
        @srank = ();
      }

      # Remove Octaves during Quadragesima
      if ($srank[0] =~ /in.*octava/i && $tname =~ /Quad\d|Quadp3\-[3-6]/) {
        $sfile = shift @commemoentries;

        if (checklatinfile(\$sfile)) {
          $sname = "$sfile.txt";
          %saint = %{setupstring('Latin', $sname)};
          $srank = $saint{Rank};
          @srank = split(";;", $srank);
        } else {
          $srank = '';
          %saint = {};
          @srank = ();
        }
      }

      # If a Sanctoral feast has been side as per the temporal cycle, e.g. Spineæ Coronæ DNJC
      if ($tempTransfer && $tempTransfer !~ /Tempora/) {
        $tempTransfer = subdirname('Sancti', $version) . "$tempTransfer";

        if (checklatinfile(\$tempTransfer)) {
          my %tempTransfer = %{setupstring('Latin', "$tempTransfer.txt")};
          my $tTrank = $tempTransfer{Rank};
          my @tTrank = split(";;", $tTrank);

          if ($tTrank[2] >= $srank[2]) {

            # If the moveable feast outranks the immovable, commemorate the latter
            unshift @commemoentries, $sfile;
            $sname = "$tempTransfer.txt";
            %saint = %tempTransfer;
            $srank = $tTrank;
            @srank = @tTrank;
          } else {

            # If the moveable feast doesn't outrank the immovable, commemorate the former
            unshift @commemoentries, $tempTransfer;
          }
        }
      }

      if ($tomorrow) {
        $svesp = 1;

        if ( $version !~ /196|Trident/
          && $hora =~ /Completorium/i
          && $month == 11
          && (($day == 1 && $dayofweek != 0) || ($day == 2 && $dayofweek == 1)))
        {

          # Office of All Souls supersedes All Saints/Dominica at Completorium from 1911 to 1959
          $srank[2] = 7;
          $srank =~ s/;;[0-9]/;;7/;
          $error .= $hora;
        } elsif ($version =~ /196/ && $month == 11 && $day == 1) {

          # 1960: Office of All Souls' day begins at Matins???
          $srank[2] = 1;
          $srank = '';
        } elsif ($version !~ /196/ && $srank && ($tname =~ /Quadp3\-3/i || $tname =~ /Quad6\-[1-3]/i)) {
          $srank[2] = 1.1;    # Feria privilegiata: Sancti gets commemorated only
        } elsif ($month == 12 && $day == 23)
        {                     # ensure the Dominica IV adventus win in case it has a "1st Vespers" on Dec 23
          $srank = '';
          %saint = {};
          $sname = '';
          @srank = ();
        }
      } elsif ($hora =~ /(Vespera|Completorium)/i) {
        $svesp = 3;

        # restrict II. Vespers
        if (
          ($saint{Rule} =~ /No secunda Vespera/i && $version !~ /196/)

          # Vigils with the ackward exception of S. Lawrence in 1960 rules
          || ($srank =~ /vigilia/i
            && ($version !~ /196/ || $sname !~ /08\-09/))

          # Office of All Souls supersedes All Saints at Completorium from 1911 to 1959
          || ( $version !~ /196|Trident/
            && $hora =~ /Completorium/i
            && $month == 11
            && $day == 1
            && $dayofweek != 6)
          || ($srank[2] < 2 && $trank && !($month == 1 && $day > 6 && $day < 13))    # Simplex end after None.
          || ( $version =~ /1955|Monastic.*Divino|1963/
            && $srank[2] >= 2.2
            && $srank[2] < 2.9
            && $srank[1] =~ /Semiduplex/i)    # Reduced to Simplex/Comm ad Laudes tantum ends after None.
        ) {
          $srank = '';
          %saint = {};
          $sname = '';
          @srank = ();
        } elsif (($version !~ /196/ || $dayofweek == 6)
          && $month == 11
          && $srank =~ /Omnium Fidelium defunctorum/i
          && !$caller)
        {
          # Office of All Souls' day ends after None.
          $srank[2] = 1;
          $srank = '';
        } elsif ($version !~ /196/ && $srank && ($tname =~ /Quadp3\-3/i || $tname =~ /Quad6\-[1-3]/i)) {

          #$srank[2] = 1.1;    # Feria privilegiata: only comm. (not in Second Vespers)
        }
      } else {
        $svesp = 2;    # keine Vesper
      }

      if (
        ($trank[2] >= (($version =~ /19(?:55|6)/i) ? 6 : 7) && $srank[2] < 6)
        || (
          $trank !~ /Dominica(?!.*Trinitatis)|Feria|Sabbato|In Octava/i && (
            ($trank[2] >= 6 && $srank[2] < 2.1)    # on Duplex I. cl nothing of Simplex and common octaves
            || ($trank[2] >= 5 && $srank[2] == 2 && $srank[2] =~ /infra octavam|post Octavam Asc|Vigilia Pent/i)
          )
        )                                          # on Duplex II. cl nothing of common octaves
        || (
          $version =~ /19(?:55|6)/i
          && (
            ($srank =~ /vigil/i && $dayofweek == 0 && $month < 12)    # #3873: ensure no Vigil on Sunday except Nativity
            || ($srank =~ /(infra octavam|in octava)/i && nooctnat())
          )
        )
        || ( $version =~ /1960/
          && $dayofweek == 0
          && (($trank[2] >= 6 && $srank[2] < 6) || ($trank[2] >= 5 && $srank[2] < 5)))
      ) {
        $srank = '';
        %saint = {};
        $sname = '';
        @srank = ();
        @commemoentries = ();
      } elsif (
        $version =~ /196/
        && (
          (
               $srank[2] >= 6
            && $trank[2] < 6
            && !($trank[2] == 2.1 || $trank[2] == 3.9 || $trank[2] == 4.9 || $trank[0] =~ /Dominica/i)
          )
          || ( $trank[0] =~ /Dominica/i
            && $dayname[0] !~ /Nat1/i
            && $trank[2] <= 5
            && $srank[2] >= 5
            && $saint{Rule} =~ /Festum Domini/i)
        )
      ) {
        $tname = $trank = '';
        @trank = ();
        %tempora = {};
      } elsif ($version =~ /1955|Monastic.*Divino|1963/
        && $srank[2] >= 2.2
        && $srank[2] < 2.9
        && $srank[1] =~ /Semiduplex/i)
      {
        $srank[2] = ($version =~ /Monastic/i)
          ? 1.1     #Monastic post-DA: reduced to Memoria unless Octave
          : 1.2;    #1955: Semiduplex reduced to Simplex
      }
    } else {
      $srank = '';
      %saint = {};
      $sname = '';
      @srank = ();
    }
  }

  # In Festo Sanctae Mariae Sabbato according to the rubrics.
  if ( $dayofweek == 6
    && $trank[2] < 1.4
    && $srank[2] < 1.4
    && !$transfervigil
    && (!$tommorow || $version =~ /196/)
    && $testmode ne 'Sanctoral')
  {
    $scriptura = $tname unless $tomorrow;

    if ($trank[2] == 1.15) {
      $tname =~ s/\.txt$//;
      unshift(@commemoentries, $tname);
      $commemoratio = $tname;
      $comrank = $trank[2];
    }

    $tempora{Rank} = $trank = "Sanctæ Mariæ Sabbato;;Simplex;;1.3;;vide $C10";
    $tname = subdirname('Commune', $version) . "$C10.txt";
    @trank = split(";;", $trank);
  }

  if (
    $version =~ /Trid/i
    && ( ($trank[2] < 5.1 && $trank[2] > 4.2 && $trank[0] =~ /Dominica/i && $version !~ /altovadensis/i)
      || ($trank[0] =~ /infra octavam Corp/i && $version !~ /Cist/i))
  ) {

    # before Divino: Dominica minor and infra 8vam CC is outranked by any Duplex
    $trank[2] = 2.9;
  } elsif ($version =~ /divino|altovadensis/i && ($trank[2] < 5.1 && $trank[0] =~ /Dominica/i)) {

    # Divino: Dominica minor raised to beat Duplex majus / Cistercian 1957: to beat MM. min
    $trank[2] = $version =~ /divino/i ? 4.9 : 3.9;
  } elsif ($version =~ /196/ && $tname =~ /Nat1/i && $day > 28) {

    # commemoration of the Christmas Octave according to the rubrics
    $sname = subdirname('Tempora', $version) . "Nat$day";
    %saint = %{setupstring('Latin', $sname)};
    $srank = $saint{Rank};
    @srank = split(";;", $srank);
  } elsif ($dayname[0] =~ /Adv|Quad/ && $srank[2] > 6 && $sname !~ /12-24/ && $saint{Rule} !~ /Patronus/) {

    # Making sure Duplex I. classis only outranks Major Sundays (after 1897) or Ferias when it is allowed by the rubrics
    $srank[2] = 6.01;
  }

  if ($tname =~ /Epi1\-0/i && $srank[2] == 5.6) {

    # Ensure that the dies infra Octavam Epiphaniæ does not outrank the Sunday infra Octavam or the Feast of the Holy Family
    $srank[2] = 2.9;
  }

  # Sort out occurrence between the sanctoral and temporal cycles.
  # Dispose of some cases in which the office can't be sanctoral:
  if ( !$srank[2]
    || ($version =~ /19(?:55|6)|Monastic.*Divino/i && $srank[2] <= 1.1)
    || $trank[0] =~ /Sanctæ Mariæ Sabbato/i)
  {
    # if we have no sanctoral office, or it was reduced to a commemoration by Cum nostra or its our Lady on Saturday
    $sanctoraloffice = 0;    # Office is temporal
  } elsif ($srank[2] > $trank[2]) {
    $sanctoraloffice = 1;    # Main case: If the sanctoral office outranks the temporal, the former takes precedence.
  } elsif ($trank[0] =~ /Dominica/i && $dayname[0] !~ /Nat1/i) {

    # On some Sundays, the sanctoral office can still win in certain circumstances, even if it doesn't outrank the Sunday numerically.
    if ($version =~ /196/) {

      # With the 1960 rubrics, II. cl. feasts of the Lord and all I. cl. feasts beat II. cl. Sundays.
      if ($trank[2] <= 5 && ($srank[2] >= 6 || ($srank[2] >= 5 && $saint{Rule} =~ /Festum Domini/i))) {
        $sanctoraloffice = 1;
      } elsif ($srank[0] =~ /Conceptione Immaculata/) {    # && $svesp == 3) {
         # RG 15: As an exception to the general rule, the Immaculate Conception is preferred to the Second Sunday of Advent in occurrence (but not in concurrence).
        $sanctoraloffice = 1;
      } else {
        $sanctoraloffice = 0;
      }
    } elsif ($saint{Rule} =~ /Festum Domini/i && $srank[2] >= 2 && $trank[2] <= 5) {

      # Pre-1960, feasts of the Lord of nine lessons take precedence over a lesser Sunday.
      $sanctoraloffice = 1;
      $srank[2] = 4.9 + $srank[2] / 100;    # to keep the Vespers in concurrence with other Duplex feasts
    } else {
      $sanctoraloffice = 0;
    }
  } elsif ($missa && $srank[1] eq 'Vigilia' && $trank[0] =~ /Advent/ && $trank[0] !~ /Quatt?uor/) {

    # Vigil of St. Andrews and St. Thomas, Apostels, in Missa only
    $sanctoraloffice = 1;
  } else {
    $sanctoraloffice = 0;
  }

  if ($sanctoraloffice) {
    $rank = $srank[2];
    $officename[1] = "$srank[0] $srank[1]";
    $winner = $sname;
    $vespera = $svesp;

    if (my ($new_ct, $new_c) = extract_common($srank[3], $rank, $version, $dayname[0] =~ /Pasc/)) {
      ($communetype, $commune) = ($new_ct, $new_c);
    }

    if ($srank[3] =~ /^(ex|vide)\s*(C[0-9]+[a-z]*)/i) {
      my $c = getdialog('communes');
      $c =~ s/\n//sg;
      my %communesname = split(',', $c);
      $commune =~ /^.*(C\d.*)\.txt/;
      $officename[1] .= "\n$communetype $communesname{$1} [$commune]";
    }

    if ($winner =~ /01-12t/ && $hora =~ /laudes/i) {
      unshift(@commemoentries, 'Sancti/01-06.txt');
      $commemoratio = 'Sancti/01-06.txt';
      $comrank = 5.6;
    } elsif (($srank[2] < 7 && $sname !~ /01-01/)
      && ($trank[2] >= ($srank[2] >= 5 ? 2.1 : 1.5) || ($version =~ /cist/i && $trank[2] == 1.15))
      && !($srank[0] =~ /Sangu/i && $trank[0] =~ /Cor[dp]/i))
    {    # incl. github #2950 #4586
      unshift(@commemoentries, $tname);
      $commemoratio = $tname;
      $comrank = $trank[2];
      $cvespera = $tvesp;
      $officename[2] = "Commemoratio: $trank[0]";
      $officename[2] =~ s/:/ ad Laudes \& Matutinum:/ if $tfile =~ /Pasc5\-[13]/i;    # Rogation Monday and Vigilia Acs
      $officename[2] =~ s/:/ ad Laudes tantum:/ if $trank[0] =~ /Quattuor.*Sept/;     # QT in Sep
    } elsif (my $transferedC = $commemoentries[0]) {
      $commemoratio = "$transferedC.txt";
      my %tc = %{setupstring('Latin', "$transferedC.txt")};
      my @cr = split(";;", $tc{Rank});

      # Pre-1960: Simplex have no 2nd Vespers
      unless ($version !~ /196/ && $svesp == 3 && $cr[2] < 2) {
        $comrank = $cr[2];
        $cvespera = $svesp;
        $officename[2] = "Commemoratio: $cr[0]";

        if ($version =~ /196/i) {
          $officename[2] =~ s/:/ ad Laudes tantum:/ if $cr[2] < 6;
        } elsif ($version !~ /trident/i && $srank[2] >= 6) {
          $officename[2] =~ s/:/ ad Laudes tantum:/
            if $cr[2] < 4.2 && $cr[2] != 2.1 && $srank[0] !~ /infra octavam|post Octavam Asc|Vigilia Pent/i;
        } elsif ($srank[2] >= 6
          && $srank[0] !~ /in.*octava|post Octavam Asc|Vigilia Pent/i
          && $cr[2] < 3.1
          && $cr[2] != 2.999)
        {

          # for Tridentine:  either Transfer or no Commemoration in Duplex I. cl. (of Sanctoral) unless dies 8va
          $commemoratio = '';
          $comrank = 0;
          @commemoentries = ();
          $officename[2] = '';
        } elsif ($srank[2] >= 5 && $cr[2] < 2 && $srank[0] !~ /infra octavam|post Octavam Asc|Vigilia Pent/i) {
          $officename[2] =~ s/:/ ad Laudes \& Matutinum:/;
        }
      }
    } elsif ($transfered) {    #&& !$vflag)
      if ($hora !~ /Vespera|Completorium/i) {
        my %t = %{officestring('Latin', "$transfered.txt")};

        if (%t) {
          my @tr = split(";;", $t{Rank});
          my $tr = shift @tr;
          $officename[2] = "Transfer: $tr";
        } else {
          $officename[2] = "Transfer: $tday file not found";
        }
      }
      $commemoratio = '';
      $comrank = 0;
    } else {
      $comrank = 0;
      $commemoratio = '';
    }

    if (!$officename[2] && $transfervigil) {
      my %vw = %{setupstring('Latin', $transfervigil)};

      if (%vw) {
        my $o = $vw{'Oratio Vigilia'};

        if ($o =~ /!.*?(Vigilia .*)/) {
          $officename[2] = "Commemoratio: $1";
        }
      }
    }

    if (!$officename[2] && ($saint{'Commemoratio 2'} || $saint{'Commemoratio'})) {
      ($_) = split(/\n/, $saint{'Commemoratio 2'} || $saint{'Commemoratio'});

      if (/\@([a-z0-9\/\-]+?)\:/isx) {
        my %s = %{setupstring('Latin', "$1.txt")};
        $_ = "!Commemoratio " . $s{'Officium'};
      }
      $officename[2] = "Commemoratio: $_" if (s/^!Commemoratio //);
      $officename[2] =~ s/:/ ad Laudes tantum:/ if ($srank[2] >= 5 && $saint{'Commemoratio 2'} || $version =~ /196/);
    }

    if ( (!$hora || $hora =~ /matutinum/i || (!$officename[2] && $hora !~ /Vespera|Completorium/i))
      && $rank < 7
      && $trank[0])
    {
      $scriptura = $tname;
      %scriptura = %{officestring('Latin', $tname)};
      $officename[3] = "Tempora: $trank[0]\n" if $trank[0] && $officename[2] !~ /$trank[0]/i;
    } elsif ($missa) {
      $scriptura = $tname;
    } elsif (exists($saint{Lectio1}) && $version !~ /196/) {
      $officename[3] .= "L1 propria";
    }

  } else {    # winner is Tempora
    if ($hora !~ /Vespera/i && $trank[2] < ($version =~ /cist/i ? 1.25 : 1.5) && $transfervigil)
    {         # Vigil transfered to an empty or Simplex only day
      my $t = $transfervigil;
      my %w = setupstring('Latin', $t);

      if (%w) {
        $tname = $t;
        $trank = $w{Rank};
        @trank = split(';;', $trank);
      }
    }

    $rank = $trank[2];
    $officename[1] = "$trank[0]	$trank[1]";
    $winner = $tname;
    $vespera = $tvesp;

    if (my ($new_ct, $new_c) = extract_common($trank[3], $rank, $version, $dayname[0] =~ /Pasc/)) {
      ($communetype, $commune) = ($new_ct, $new_c);
    }

    if ($trank[3] =~ /^(ex|vide)\s*(C[0-9]+[a-z]*)/i) {
      my $c = getdialog('communes');
      $c =~ s/\n//sg;
      my %communesname = split(',', $c);
      $officename[1] .= "\n$communetype $communesname{$commune} [$commune]";
    }

    if ($version =~ /1960/ && $vespera == 1 && $rank >= 6 && $comrank < 5) {
      $commemoratio = '';
      $srank[2] = 0;
      @commemoentries = ();
    }

    my $climit1960 = climit1960($sname);

    if ($srank[0] =~ /vigil/i && $srank[0] !~ /Epiph/i) {
      $laudesonly =
        (    $dayname[0] =~ /(Adv|Quad[0-6])/i
          || ($dayname[0] =~ /Quadp3/i && $dayofweek >= 4)
          || ($dayname[0] =~ /Quadp/i && $version =~ /Monastic.*Divino/i)
          || $trank[0] =~ /Quattuor Temporum Sept/)
        ? ' ad Missam tantum'
        : ' ad Laudes tantum';
    } else {
      $laudesonly = ($missa) ? '' : ($climit1960 == 2) ? ' ad Laudes tantum' : '';
    }

    if ( $srank[2]
      && $climit1960
      && $tempora{Rule} !~ /omit.*? commemoratio/i
      && $tempora{Rule} !~ /No commemoratio/i)
    {

      if (($hora =~ /laudes/i || $missa) || $climit1960 == 1) {
        unshift(@commemoentries, $sname);
        $commemoratio = $sname;
        $comrank = $srank[2];
        $cvespera = $svesp;
      }

      # Don't say "Commemoratio in Commemoratione"
      my $comm = $srank[0] =~ /^In Commemoratione/ ? '' : 'Commemoratio:';

      #$officename[2] = "$comm$laudesonly: $srank[0]";
      $officename[2] = "$comm $srank[0]";

      if ($version =~ /196/i) {
        $officename[2] =~ s/:/ $laudesonly:/ if ($trank[2] >= 5 && $srank[2] < 2) || ($climit1960 == 2);
      } elsif ($version !~ /trident/i && $trank[2] >= 6) {
        $officename[2] =~ s/:/ ad Laudes tantum:/
          if $srank[2] < 4.2
          && $srank[2] != 2.1
          && $trank[0] !~
          /infra octavam|Vigilia Pent|cinerum|majoris hebd|in Octava|Albis|Quattuor Temporum Pentecostes/i
          && $tname !~ /Adv|Quad/i;
      } elsif ($laudesonly) {
        $officename[2] =~ s/:/ $laudesonly:/;
      } else {
        $officename[2] =~ s/:/ ad Laudes \& Matutinum:/
          if $trank[2] >= 5
          && $srank[2] < 2
          && $trank[0] !~ /infra octavam|Vigilia Pent|cinerum|majoris hebd|in Octava|Albis/i
          && $tname !~ /Adv|Quad/i;
      }

      if ($version =~ /196/i && $officename[2] =~ /Januarii/i) { $officename[2] = ''; }
    } elsif ((my $transferedC = $commemoentries[0])
      && $tempora{Rule} !~ /omit.*? commemoratio/i
      && ($tempora{Rule} !~ /No commemoratio/i))
    {
      $commemoratio = "$transferedC.txt";
      $climit1960 = climit1960($commemoratio);

      if ($climit1960) {
        $laudesonly = ($missa) ? '' : ($climit1960 == 2) ? ' ad Laudes tantum' : '';
        my %tc = %{setupstring('Latin', $commemoratio)};
        my @cr = split(";;", $tc{Rank});
        $comrank = $cr[2];
        $cvespera = $svesp;
        $officename[2] = "Commemoratio: $cr[0]";

        if ($version =~ /196/i) {
          $officename[2] =~ s/:/ $laudesonly:/ if ($trank[2] >= 5 && $cr[2] < 2) || ($climit1960 == 2);
        } elsif ($version !~ /trident/i && $trank[2] >= 6) {
          $officename[2] =~ s/:/ ad Laudes tantum:/
            if $cr[2] < 4.2 && $cr[2] != 2.1 && $trank[0] !~ /infra octavam|Vigilia Pent|cinerum|majoris hebd/i;
        } elsif ($laudesonly) {
          $officename[2] =~ s/:/ $laudesonly:/;
        } else {
          $officename[2] =~ s/:/ ad Laudes \& Matutinum:/
            if $trank[2] >= 5 && $cr[2] < 2 && $trank[0] !~ /infra octavam|Vigilia Pent|cinerum|majoris hebd/i;
        }
      } else {
        $commemoratio = '';
        @commemoentries = ();
      }
    } elsif ($transfered) {
      if ($hora !~ /Vespera|Completorium/i) {
        my %t = %{officestring('Latin', "$transfered.txt")};

        if (%t) {
          my @tr = split(";;", $t{Rank});
          my $tr = shift @tr;
          $officename[2] = "Transfer: $tr";
        } else {
          $officename[2] = "Transfer: $transfered file not found";
        }
      }
      $commemoratio = '';
      $comrank = 0;
    } else {
      $commemoratio = '';
      $comrank = 0;
    }

    if ( ($winner =~ /Epi1\-0a/ || ($winner =~ /Epi1\-0/ && $version =~ /altovadensis/i))
      && ($hora =~ /laudes/i || ($vespera == 3 && $day != 12)))
    {
      unshift(@commemoentries, 'Sancti/01-06.txt');
      $commemoratio = 'Sancti/01-06.txt';
      $comrank = 5.6;
    }

    if (!$commemoratio && $sname) {    # if only a Vigil to be commemorated
      $sname =~ s/v\././;
      my %s = %{setupstring('Latin', $sname)};
      if ($s{Rank} =~ /Vigil/i && exists($s{Commemoratio})) { $commemorated = $sname; }
      if ($s{Rank} =~ /Vigil/i && exists($s{"Commemoratio 2"})) { $commemorated = $sname; }
    }

  }

  if (
    !$missa
    && (!$hora
      || $hora =~ /matutinum/i
      || (!$officename[2] && $hora !~ /Vespera|Completorium/i && $saint{Rule} !~ /Lectio1 temp/i))
    && $rank < 7
    && $trank[0]
  ) {
    my $ittable = initiarule($month, $day, $year);

    if (
      $version !~ /196/
      && (
        !$sanctoraloffice
        || !(
             (exists($saint{"Lectio1"}) || $saint{Rule} =~ /In 1 Nocturno lectiones ex/i)
          && ($saint{Rule} !~ /Lectio1 Quad/i || $tname =~ /Quad(\d|p3\-[3456])/i)
        )
        && exists($scriptura{Lectio1})
        && $scriptura{Lectio1} !~ /evang[eé]lii/i
        && ( $saint{Rank} !~ /\;\;ex /
          || $saint{Rule} =~ /Lectio1 temp/i)
      )
    ) {

      if ($ittable && $ittable =~ /\~H$/) {

        # If we have transferred scripture which is not coming "after" the actual day's
        # we put the source of the transferred Letio1 into the headline
        my @tsfile = split('~', $ittable);
        my $tsfile = subdirname('Tempora', $version) . $tsfile[0] . ".txt";
        %tscrip = %{officestring('Latin', $tsfile)};
        $tsrank = $tscrip{Rank} || $tscrip{Scriptura};
        $tsrank =~ s/\s*;;.*|\s*$//s;
        $officename[3] .= "R1 de Historia ut in $tsrank\n";
      } elsif ($ittable || $initia || ($winner =~ /Nat1-0|Nat30/ && $version =~ /^Trident/i)) {
        my ($lnum, $incipit, $source, $verbum);

        my %tw = $sanctoraloffice ? %scriptura : %tempora;
        %tw = resolveitable(\%tw, $ittable, 'Latin') if $ittable;
        %tw = resolveTempNat(\%tw, 'Latin', 1, 'none') if $winner =~ /Nat1-0|Nat30/ && $version =~ /^Trident/i;

        my @tsfile = split('~', $ittable);

        if (!$ittable || $ittable =~ /~A/) {
          unshift(@tsfile, $tfile);
        }

        my $tweek = our $monthday =~ /^(\d+)/ ? $1 : $weekname;

        while (!$lnum || $lnum < ($version =~ /monastic/i ? 4 : 3)) {

          $lnum++;
          $tw{"Lectio$lnum"} =~ /(?:([\w\s]+?)\n)?(?:\!([\d\s\w-:]+?)\n)?/s;
          $incipit = $1;
          $source = $2;
          next unless $incipit;

          my $tsfile = shift @tsfile;

          $officename[3] .= "L$lnum $incipit";

          if (!$tsfile || $tsfile =~ /^[ABRH]$/ || $tsfile eq $tfile) {
            if ($trank[0] =~ /(Dominica|Feria|Sabbato)/) {
              $officename[3] .= $sanctoraloffice ? " ex $1 curr.\n" : "\n";
            }
            next;
          } elsif ($tsfile eq "$tweek-" . ($dayofweek - 1)) {
            $officename[3] .= " ex heri\n";
            next;
          } elsif ($tsfile eq "$tweek-" . ($dayofweek + 1)) {
            $officename[3] .= " e cras\n";
            next;
          }

          # If we have transferred scripture which is not coming "after" the actual day's
          # we put the source of the transferred Letio1 into the headline
          $tsfile = subdirname('Tempora', $version) . $tsfile . ".txt";
          %tscrip = %{officestring('Latin', $tsfile)};
          $tsrank = $tscrip{Rank} || $tscrip{Scriptura};
          $tsrank =~ s/\s*;;.*|\s*$//s;

          $officename[3] .= " e $tsrank\n" if $tsfile !~ $tfile && $tsrank;
        }
      } elsif ((!$hora || $hora =~ /matutinum/i)
        && ($version !~ /monastic/i || $tname !~ /(?:Pasc|Pent)/ || $month > 10))
      {
        $officename[3] =~ s/Tempora/Scriptura/;
      }
    } elsif (exists($saint{Lectio1}) && $version !~ /196/) {
      $officename[3] .= "L1 propria";
    } elsif ($version !~ /196/) {
      if ( $saint{Rule} =~ /In 1 Nocturno Lectiones ex (Commun[ei]|C\d+[a-z]*)(?: in (\d+) loco)?/i
        || $communetype eq 'ex')
      {
        my $loco = $2;
        my $com = (!$1 || $1 =~ /^Commun[ei]$/i) ? $commune : subdirname('Commune', $version) . "$1.txt";
        %com = %{setupstring('Latin', $com)};
        my $comName = $com{'Officium'};
        $comName =~ s/Vigilia/Homilia ut in Vigilia/;
        $comName =~ s/Commune/ex Communi/;
        $comName =~ s/^In/ut in/;
        $officename[3] .= "L1 $comName";
        $officename[3] .= " in $loco loco" if $loco > 1;
      }
    }

    $officename[3] =~ s/propria/Homilia/
      if $saint{Lectio1} =~ /\!(Matt|Marc|Luc|Joannes)\s+[0-9]+\:[0-9]+\-[0-9]+/i || $srank[0] =~ /(Vigilia)/i;

    #    if ($commemoratio) {
    #
    #      my $l1 = lectio(9, 'Latin', 'none');
    #      $error .= $l1;
    #    }
  }

  if ($month == 1 && $day < 14 && $officename[0] !~ /Epi/i) { $officename[0] = "Nat$day"; }

  if ($tomorrow) {
    @tomorrowname = @officename;
  } else {
    @dayname = @officename;
  }

  if ($version =~ /trident/i && $communetype =~ /ex/i && $rank < 1.5) { $communetype = 'vide'; }

  $comrank =~ s/\s*//g;
}

sub concurrence {

  # sort out concurrence for the day and the next day
  my ($day, $month, $year, $version, $dioecesis) = @_;

  # globals readonly
  our ($hora, $missa, $caller, $datafolder, $lang2);

  # globals set/mod here
  our ($winner, $cwinner, $rank, $crank, $commemoratio, $comrank, $commune, $communetype);
  our ($tname, $sname, $sanctoraloffice, $ctname, $csname, $csanctoraloffice);
  our (@trank, @srank, @ctrank, @csrank, @commemoentries, @ccommemoentries);
  our (%tempora, %saint, %ctempora, %csaint);
  our ($antecapitulum, $antecapitulum2);
  our ($vespera, $cvespera, $octvespera);
  our ($tvesp, $svesp, $dayofweek);
  our ($C10);
  our (%winner);
  our (@dayname, @tomorrowname);

  # globals read only
  our ($missanumber, $votive, $lang1);
  our $datafolder;

  occurrence($day, $month, $year, $version, $dioecesis, 1);    # get next day's office
  $cwinner = $winner;
  $crank = $rank;
  my $ccomrank = $comrank;
  my $ccommune = $commune;
  my $ccommunetype = $communetype;
  @ctrank = @trank;
  @csrank = @srank;
  @ccommemoentries = @commemoentries;
  $ctname = $tname;
  $csname = $sname;
  $csanctoraloffice = $sanctoraloffice;
  %ctempora = %tempora;
  %csaint = %saint;
  my %cwinner = $csanctoraloffice ? %csaint : %ctempora;
  my @cwrank = $csanctoraloffice ? @csrank : @ctrank;

  occurrence($day, $month, $year, $version, $dioecesis, 0);    # get today's office
  %winner = $sanctoraloffice ? %saint : %tempora;
  my @wrank = $sanctoraloffice ? @srank : @trank;

  if ($winner{Rule} =~ /No secunda Vespera/i && $version !~ /196[03]/i) {
    @wrank = ();
    %winner = {};
    $winner = '';
    $rank = 0;
  } elsif ($dayname[0] =~ /Quadp3/ && $dayofweek == 3 && $version !~ /1960|1955/) {

    # before 1955, Ash Wednesday gave way at 2nd Vespers in concurrence to a Duplex
    $rank = $wrank[2] = 2.99;
  } elsif ($dayname[0] =~ /Quad[0-5]|Quadp|Adv|Pasc1/ && $dayofweek == 0 && $version =~ /trident(?!.*altovadensis)/i) {

    # before Divino Afflatu, the Sundays from Septuag to Judica and in Albis gave way at 2nd Vespers in concurrence to a Duplex
    $rank = $wrank[2] = 2.99;
  } elsif ($dayname[0] =~ /Quad[0-5]|Quadp|Adv|Pasc1/ && $dayofweek == 0 && $version =~ /divino|cist/i) {

    # after Divino Afflatu, the Sundays from Septuag to Judica and in Albis gave way at 2nd Vespers in concurrence to a Duplex II. cl. (Cist: MM. maj.)
    $rank = $wrank[2] = $version =~ /divino/i ? 4.9 : 3.9;
  } elsif ($wrank[0] =~ /(?<!Albis )In Octava/i && ($rank > 5 || $wrank[0] =~ /Asc|Nat|Cord/i)) {

    # Dies Octavae privilegiatae (post-Divino) and Octavae Festorum Domini, si primaria fuerint et solemniora (pre-Divino)
    # give way at 2nd Vespers to Duplex I. et II. classis only!
    $rank = $wrank[2] = 4.99 unless $version =~ /Cist/i;
  }

  if ( $cwrank[0] =~ /Dominica/i
    && $cwrank[0] !~ /infra octavam/i
    && $cwrank[1] =~ /semiduplex/i
    && $version !~ /1955|196/)
  {

    # before 1955, even Major Sundays gave way at I Vespers to a Duplex (or Duplex II. cl.)
    $cwrank[2] = $crank = $version =~ /altovadensis/i ? 3.9 : $version =~ /trident/i ? 2.9 : 4.9;
  }

  if ($cwrank[0] =~ /Dominica/i && $trank[0] =~ /infra.*octava/i
    || ($cwrank[0] =~ /infra.*octav/i && $version =~ /Trident/))
  {

    # Commemoration of Octave on Saturday from 2nd Vespers
    $octvespera = 3 unless $version =~ /196/;

    # On Saturday in Cist. rite, it's always from 1st Vespers
    $octvespera = 1 if $version =~ /cist/i && $dayofweek == 6;
  } elsif ($cwrank[0] =~ /infra.*octava|Vigilia Pent/i
    && ($wrank[0] =~ /Dominica/i || ($winner =~ /Sancti/ && $wrank !~ /infra.*octava/i))
    && $version =~ /divino/i)
  {

    # Commemoration of resumed Octave on Sunday from 1st Vespers (Divino only)
    $octvespera = 1;
  }

  if (
    (
      # If tomorrow is a Sunday, get rid of today's tempora completely;
      # necessary Commemorations are handled in the Sunday's database file
      $ctrank[0] =~ /(?<!De )Dominica|Trinitatis/i

      # Tridentine pre-1900: If tomorrow is Saturday, December 30, remove today's tempora
      #                      to avoid double commemoration of the Octave of the Nativity
      || ($ctrank[0] =~ /(?:De Dominica|Diei VI) .* Nativitatis/i && $dayofweek > 0)
    )

    # After 1955: No more first Vespers for Easter Sunday
    && !($version =~ /19(?:55|6)|altovadensis/i && $ctrank[0] =~ /Dominica Resurrectionis/i)
  ) {

    if ($sanctoraloffice && $srank[0] !~ /infra octavam Nativitatis$/i) {
      if ($commemoentries[0] =~ /tempora/i) {
        shift @commemoentries;

        if (@commemoentries) {
          $commemoratio = $commemoentries[0];
          my %tc = %{setupstring('Latin', $commemoratio)};
          my @cr = split(";;", $tc{Rank});
          $comrank = $cr[2];
        } else {
          $commemoratio = '';
          $comrank = 0;
        }
      }
    } else {
      %winner = {};
      $winner = '';
      $rank = 0;
    }
    %tempora = {};
    @trank = '';
    $tname = '';
  }

  if (
    $cwinner{Rule} =~ /No prima vespera/i

    # Reduced 1955: No 1st Vespers except for Duplex I. cl & II. cl & Dominica
    || ($version =~ /1955/ && $cwrank[2] < 5)

    # In 1960, II. cl. feasts have I. Vespers if and only if they're feasts of the Lord on a Sunday.
    # Barroux differs: all II. cl. feasts and C10 have I. Vespers
    || ( $version =~ /196/
      && $version !~ /Barroux/
      && $cwrank[2] <
      (($cwrank[0] =~ /Dominica/i || ($cwinner{Rule} =~ /Festum Domini/i && $dayofweek == 6)) ? 5 : 6))

    || ($version =~ /Barroux/ && $cwrank[2] < 5 && $cwinner{Rank} !~ /C10/)

    # no Ferias, Vigils and infra Oct days
    || ( $cwinner{Rank} =~ /Feria|Sabbato|Vigilia|Quat[t]*uor/i
      && $cwinner{Rank} !~ /in Vigilia Epi|in octava|infra octavam|Dominica|C10/i)

    # before DA:  infra octavam always gets commemorated as at 2nd Vespers;
    # Trid 1906:  if S. Thomæ Cantuariensis is on Sunday, prevent duplicate commemorations
    # after DA:   infra 8vam at 2nd vespers also when the office is of the octave
    || (
         $cwinner{Rank} =~ /infra octavam|Vigilia Pent/i
      && $cwinner{Rank} !~ /Dominica/i
      && ($version =~ /trident/i || $sanctoraloffice == $csanctoraloffice)
      && ( $winner{Rank} =~ /infra octavam|post Octavam Asc|Quat.*Pent|Dominica (Resurrectionis|Pentecostes)/i
        || $trank[0] =~ /Dominica infra octavam Nat/i)
    )

    # infra 8vam Pasch & Pent
    || ($weekname =~ /Pasc[07]/i && $cwinner{Rank} !~ /Dominica/i)

    # no commemoration of the Octave of S. Stephen after DA
    || ($winner =~ /01-01/ && $version !~ /trident/i)

    # sort out BVM concurrent with BMV
    || ($cwinner{Rank} =~ /C10/i && $winner{Rank} =~ /C1[01]/i)

    # no 1st Vespers of Easter after 1955
    || ($version =~ /19(?:55|6)/i && $cwinner{Rank} =~ /Dominica Resurrectionis|Patrocinii S. Joseph/i)

    # TODO: last condition should be made obsolete and handled via database
    || ($version =~ /19(?:55|6)/
      && ($cwinner{Rank} =~ /octav/i && $cwinner{Rank} !~ /dominica|cum Octava/i && $cwrank[2] < 6))
  ) {

    if (
      $ccomrank >= (
             $rank >= ($version =~ /trident/i ? 6 : 5)
          && $cwrank[0] !~ /feria|sabbato|octava/i ? 2.1 : $version !~ /cist/i ? 1.1 : 1
      )
      && $ccomrank !~ 1.5
      && $version !~ /1955|196/
    ) {
      $vespera = 3;
      $dayname[3] = $tomorrowname[3] = "Vespera de Officio occurente, Commemoratio Sanctorum crastinorum tantum";
      $cwrank = '';
      $ctname = '';
      %cwinner = {};
      @cwrank = ();
      $cwinner = '';
      $crank = 0;
      $cvespera = 0;
    } elsif (($csanctoraloffice && $cwrank[0] !~ /infra octavam Epi/i || $cwinner =~ /Nat2-0/i)
      && $version !~ /1955|196/)
    {
      $vespera = 3;

      if ($sanctoraloffice) {
        $dayname[3] = "Vespera de Officio occurente; nihil de sequenti";
      } else {
        $dayname[3] = "Vespera de Tempore occurente; nihil de sequenti";
      }
      $cwrank = '';
      $csname = '';
      %cwinner = {};
      @cwrank = ();
      $cwinner = '';
      $crank = 0;
      $cvespera = 0;
      @ccommemoentries = ();
    } else {
      $vespera = 3;
      $dayname[2] = ''
        unless $dayname[2] =~ /Dominica|Advent|Quadr|Pass|Asc/i
        || ($comrank >= 2.1 && $dayname[2] !~ /ad Laudes|Rogatio/i);

      if ($sanctoraloffice) {
        $dayname[3] = "Vespera de Officio occurente" unless $version =~ /1955|196/;
      } else {
        $dayname[3] = "Vespera de Tempore occurente" unless $version =~ /1955|196/;
      }
      $cwrank = '';
      $ctname = '';
      %cwinner = {};
      @cwrank = ();
      $cwinner = '';
      $crank = 0;
      $cvespera = 0;
      @ccommemoentries = ();
    }
  } elsif (!$sanctoraloffice && !$csanctoraloffice && $cwinner !~ /C10/) {

    # two "concurrent" Tempora
    if ($crank >= $rank || $tempora{Rule} =~ /No secunda vespera/i) {
      $vespera = 1;
      $tvesp = 1;
      $cvespera = 0;
      $winner = $cwinner;

      if ($crank < 7 && ($crank != 6.5 && $crank != 6) && $comrank > 2 && $cwinner{Rule} !~ /no commemoratio/i) {

        # Unless the next day is a genuine Duplex I. classis feast, Semiduplex saints get commemorated
        my $hodie = $comrank >= $ccomrank ? 'hodiernorum tantum' : 'tantum';
        $tomorrowname[3] = $dayname[3] = "Vespera de sequenti; Commemoratio Sanctorum $hodie";
      } else {
        $tomorrowname[3] = "Vespera de sequenti.";
        @commemoentries = ();
        $commemoratio = '';
      }
      @dayname = @tomorrowname;
      $rank = $crank;
      $commune = $ccommune;
      $communetype = $ccommunetype;
      $cwinner = '';
      %cwinner = {};
    } else {
      $vespera = 3;
      $tvesp = 3;
      $dayname[3] = "Vespera de Tempore præcedenti; nihil de sequenti";
      $ctrank = '';
      $ctname = '';
      %cwinner = {};
      @cwrank = ();
      $cwinner = '';
      $crank = 0;
      $cvespera = 0;
    }
  } else {

    #  before DA, more Semiduplex and Duplex where treated as "A capitulo"
    # In Cisterciense, even MM. maj is A capitulo in concurrence with Dom. I. classis
    # In Altovadensis, even MM. min is A capitulo in concurrence with any Sunday
    my $flrank =
        ($version =~ /cist/i && $cwinner{Rank} =~ /Dominica/i)
      ? ($rank < ($tomorrowname[0] =~ /Adv1|Quad[156]/ ? 4.9 : $version =~ /altovadensis/i ? 3.9 : 2.9) ? 2 : $rank)
      : $version =~ /trident/i ? (
          ($rank < 2.9 && !($rank == 2.1 && $winner{Rank} !~ /infra Octavam/i)) ? 2
        : ((($rank >= 3 && $rank < 3.9) || ($rank >= 4.1 && $rank < 4.9)) && $rank != 3.9 && $rank != 3.2) ? 3
        : $rank
      )
      : $rank;
    my $flcrank =
      $version =~ /cist/i && $cwinner{Rank} =~ /Dominica/i
      ? 2
      : $version =~ /trident/i ? (
        $crank < 2.91
        ? ($crank > 2 ? 2 : $crank)
        : (
            $cwinner{Rank} =~ /Dominica/i ? 2.99
          : ($crank < 3.9 || ($crank >= 4.1 && $crank < 4.9)) ? 3
          : $crank
        )
      )
      : ($version =~ /divino/i && $cwinner{Rank} =~ /Dominica/i) ? 4.9
      : $crank;

    # in 1906, infra 8vam is no longer equal to Semiduplex but still to Sunday in precedence but not sequence
    if ($version =~ /1906/ && $winner{Rank} =~ /infra Octavam/i && $crank == 2.2) {
      $flcrank = 2.2;
    } elsif ($version =~ /1906/ && $cwinner{Rank} =~ /infra Octavam/i && $rank == 2.2) {
      $flrank = 2.2;
    }

    if (
      # Rubr. 1960 n. 105: a I. cl. feast of a Saint before a I. cl. Sunday are of the same class:
      # 2nd Vespers of the feast in their entirety, commemoration of the Sunday
      # (e.g. the Annunciation before Laetare, St. Joseph before a Sunday of Lent)
         $version =~ /196/
      && $rank >= 6
      && $crank >= 6
      && $crank > $rank
      && $sanctoraloffice
      && !$csanctoraloffice
      && $cwrank[0] =~ /Dominica/i
    ) {
      $vespera = 3;
      $cvespera = 1;
      $commemoratio = $cwinner;
      $dayname[2] = "Commemoratio: $cwrank[0]";
      $dayname[3] = "Vespera de præcedenti; commemoratio de sequenti";
      $dayname[3] .= " Dominica" if $cwinner{Rank} =~ /Dominica/i;
    } elsif (

      # On Saturday, 1st Vespers gets commemorated in Festis I. cl. github #3907
      ($rank >= (($version =~ /19(?:55|6)/ && $version !~ /Barroux/ && $dayofweek < 6) ? 6 : 7) && $crank < 6)

      # Rubr. 1960 nn. 104, 112 a: a I. cl. feast of the Lord before a lesser feast of the Lord:
      # 2nd Vespers of the former, nothing of the latter (the Epiphany on a Saturday, the Holy Family)
      || ( $version =~ /196/
        && $rank >= 6
        && $crank
        && $crank < $rank
        && $winner{Rule} =~ /Festum Domini/i
        && $cwinner{Rule} =~ /Festum Domini/i)

      # Rubr. 1960: on a II. cl Sunday nothing at 1st Vespers in concurrence with a Feast of the Lord
      || ( $version =~ /196/
        && ($cwinner{Rank} =~ /Dominica/i && $dayname[0] !~ /Nat1/i && $crank <= 5)
        && ($rank >= 5 && $winner{Rule} =~ /Festum Domini/i))

      # on Trid: Duplex I. cl / DA: II. cl no commemoration of following Simplex and Common Octaves
      || ( $rank >= ($version =~ /cist/i ? 7 : $version =~ /trident/i ? 6 : 5)
        && $winner !~ /feria|in.*octava/i
        && $crank < 2.1)

      # no commemoration of Precious Blood on the Feast of the Sacred Heart: Github #4586
      || ($winner =~ /Pent02-5/ && $cwinner =~ /07-01\./)
    ) {
      $dayname[3] = "Vespera de præcedenti; nihil de sequenti";
      $cwinner = '';
      %cwinner = ();
      $vespera = 3;
      $crank = 0;
      $cvespera = 0;
      @ccommemoentries = ();
      $ccomrank = 0;
    } elsif (

      # No 2nd Vespers of a Simplex
      ($rank < 2 && !($rank == 1.15 && $winner =~ /tempora/i))

      # on any Sunday or 1st Vespers of a Feast of the Lord: nothing of a preceding III. cl feast
      # on I. cl Sundays also nothing of a preceding II. cl feast
      || ( $version =~ /196/
        && ($cwrank[0] =~ /Dominica/i || $cwinner{Rule} =~ /Festum Domini/i)
        && ($rank < ($crank >= 6 ? 6 : 5) || $wrank[0] =~ /Dominica/i || $winner{Rule} =~ /Festum Domini/i))

      # in 1st Vespers of Duplex I. cl. only commemoration of Feria major, Dominica (major), 8va privilegiata and Duplex II./I. cl
      || ( $crank >= 6
        && !($rank == 1.15 || $rank == 2.1 || $rank == 2.99 || $rank == 3.9 || $rank >= 4.2)
        && $version !~ /cist/i
        && $cwrank[0] !~ /Dominica|feria|in.*octava/i)

      # on Christmas Eve and New Year's Eve, nothing of a preceding Sunday
      || ($cwinner =~ /12-25|01-01/ && $version !~ /cist/i)

      # Cist: we need Comm. of S. Silvester on 31-12
      || ($cwinner =~ /12-25/ && $version =~ /cist/i)

      # in 1st Vespers of Duplex II. cl. (Cist: Serm. maj. & min.) also commemoration of any Duplex
      || ( $crank >= 5
        && !($rank == 1.15 || $rank == 2.1 || $rank >= 2.99)
        && $cwrank[0] !~ /Dominica|feria|in.*octava/i)
    ) {
      @dayname = @tomorrowname;
      $vespera = 1;
      $cvespera = 3;

      if ( ($comrank == 1.15 || $comrank == 2.1 || $comrank == 2.99 || $comrank == 3.9)
        && $cwinner !~ /12-25|01-01/
        && !($cwinner =~ /07-01/ && $trank[0] =~ /Sangu|Cor[dp]/))
      {
        # privilidged Feria, Dominica, or infra 8vam only
        # except for Saturdays at 1st Vespers of the Sunday
        # no Commemoration of the Octaves of Ssmi Corporis and Ssmi Cordis on Precious Blood #4586
        $dayname[3] = "Vespera de sequenti; commemoratio de off. priv. tantum";
      } else {
        $dayname[3] = "Vespera de sequenti; nihil de præcedenti";
        $commemoratio = '';
        $comrank = 0;
        @commemoentries = ();
      }
      $rank = $crank;
      $commune = $ccommune;
      $communetype = $ccommunetype;
      $winner = $cwinner;
      $cwinner = '';
      %cwinner = {};
    } elsif (
      $version !~ /196/
      && ( $winner{Rank} =~ /Dominica/i
        && $dayname[0] !~ /Nat1/i
        && (($rank <= 5 && $crank > 2.1 && $cwinner{Rule} =~ /Festum Domini/i)))
    ) {
      # Pre-1960, feasts of the Lord of nine lessons take precedence over a lesser Sunday.
      # and doubles of at least the II. cl. beat all Sundays in concurrence.
      $vespera = 1;
      $cvespera = 3;
      $commemoratio = $winner;
      $tomorrowname[2] = "Commemoratio: $wrank[0]";
      $winner = $cwinner;
      $cwinner = $commemoratio;
      @dayname = @tomorrowname;
      $dayname[3] = "Vespera de sequenti; commemoratio de præcedenti Dominica";
      $rank = $crank;
      $commune = $ccommune;
      $communetype = $ccommunetype;
    } elsif (

      # Pre-1960, The other way round then above
      (
        $version !~ /196/ && ($cwinner{Rank} =~ /Dominica/i
          && $dayname[0] !~ /Nat1/i
          && (($crank <= 5 && $rank > 2.1 && $winner{Rule} =~ /Festum Domini/i)))
      )

      # In 1960, in concurrence of days of equal rank, the preceding takes precedence
      || ($version =~ /196/ && $rank >= $crank)
    ) {
      $vespera = 3;
      $cvespera = 1;
      $commemoratio = $cwinner;
      $dayname[2] = "Commemoratio: $cwrank[0]";
      $dayname[3] = "Vespera de præcedenti; commemoratio de sequenti";
      $dayname[3] .= " Dominica" if $cwinner{Rank} =~ /Dominica/i;
    } elsif ($flcrank == $flrank) {    # "flattend ranks" are equal => a capitulo
      $commemoratio = $winner;
      %commune =
        ($version =~ /trident/i || $flrank >= 5) && $commune
        ? %{officestring($lang1, $commune, 0)}
        : ();                          #  Commune psalms only in Trident or Dpx I./II.cl
      $tomorrowname[2] = "Commemoratio: $wrank[0]";
      $antecapitulum =
          (exists($winner{'Ant Vespera 3'})) ? $winner{'Ant Vespera 3'}
        : (exists($winner{'Ant Vespera'})) ? $winner{'Ant Vespera'}
        : (exists($commune{'Ant Vespera 3'})) ? $commune{'Ant Vespera 3'}
        : (exists($commune{'Ant Vespera'})) ? $commune{'Ant Vespera'}
        : '';

      if ($antecapitulum) {
        my %winner2 = %{officestring($lang2, $winner, 0)};
        my %commune2 = $commune ? %{officestring($lang2, $commune, 0)} : ();
        $antecapitulum2 =
            (exists($winner2{'Ant Vespera 3'})) ? $winner2{'Ant Vespera 3'}
          : (exists($winner2{'Ant Vespera'})) ? $winner2{'Ant Vespera'}
          : (exists($commune2{'Ant Vespera 3'})) ? $commune2{'Ant Vespera 3'}
          : (exists($commune2{'Ant Vespera'})) ? $commune2{'Ant Vespera'}
          : '';

        if (
             $winner{Rule} !~ /no Psalm5/i
          && $version !~ /monastic/i
          && ( $winner{Rule} =~ /Psalm5 Vespera3=([0-9]+)/i
            || $commune{Rule} =~ /Psalm5 Vespera3=([0-9]+)/i
            || $winner{Rule} =~ /Psalm5 Vespera=([0-9]+)/i
            || $commune{Rule} =~ /Psalm5 Vespera=([0-9]+)/i)
        ) {
          #  Hi-jacking an "unused" 6th line to pass on Psalm5 Vespera information to psalmi.pl
          $antecapitulum .= "\nPsalm5 VesperaAnte=$1";
        }

      }
      $vespera = 1;
      $cvespera = 3;
      $winner = $cwinner;
      $cwinner = $commemoratio;
      @dayname = @tomorrowname;
      $rank = $crank;
      $commune = $ccommune;
      $communetype = $ccommunetype;
      $dayname[3] = "A capitulo de sequenti; commemoratio de præcedenti";
    } elsif ($crank > $rank) {    # tommorow is outranking today
      $vespera = 1;
      $commemoratio = $winner;
      $cvespera = 3;
      $tomorrowname[2] = "Commemoratio: $wrank[0]";
      $winner = $cwinner;
      $cwinner = $commemoratio;
      @dayname = @tomorrowname;
      $rank = $crank;
      $commune = $ccommune;
      $communetype = $ccommunetype;
      $dayname[3] = "Vespera de sequenti; commemoratio de præcedenti";
    } else {                      # today is outranking tomorrow
      $commemoratio = $cwinner;
      $dayname[2] = "Commemoratio: $cwrank[0]";
      $vespera = 3;
      $cvespera = 1;
      $dayname[3] = "Vespera de præcedenti; commemoratio de sequenti";

      if ( $cwinner{Rank} =~ /infra octavam (.*?)\;|post Octavam Asc|Vigilia Pent/i
        || $ccommemoentries[0] =~ /infra octavam (.*?)\;|post Octavam Asc|Vigilia Pent/i)
      {
        my @comentries = ();
        my %cstr = ();
        my $octave = $1;

        foreach $commemo (@commemoentries) {
          if (!(-e "$datafolder/Latin/$commemo") && $commemo !~ /txt$/i) { $commemo =~ s/$/\.txt/; }
          %cstr = %{officestring('Latin', $commemo, 0)};

          unless (!%cstr
            || ($cstr{Rank} =~ /infra octavam $octave|post Octavam Asc|Vigilia Pent/i && $cstr{Rank} !~ /Dominica/i))
          {
            push(@comentries, $commemo);
          }
        }
        @commemoentries = @comentries;
      }
    }
  }

  $dayname[3] = $dayname[2] = '' if $hora =~ /completorium/i;

  ### Restrict commemoration according to the respective rubrics
  if ($vespera == 3) {    # We have 2nd Vespers:
     # In Concurrence (i.e. tomorrow): Duplex I. cl (or also II. cl) and not "just" a privileged Feria or day (in/of) Octave exludes Simplex and infra 8vam communis
    my $ranklimit =
      ($rank >= ($version =~ /trident/i ? 6 : 5) && $wrank[0] !~ /Dominica|feria|in.*octava/i) ? 2.1 : 1.1;

    # Cisterciense: Following feast gets always commemorated
    $ranklimit = 1 if $version =~ /cist/i;

    my @comentries = ();
    my %cstr = ();

    foreach $commemo (@ccommemoentries) {
      if (!(-e "$datafolder/Latin/$commemo") && $commemo !~ /txt$/i) { $commemo =~ s/$/\.txt/; }
      %cstr = %{officestring('Latin', $commemo, 1)};

      if (($commemo =~ /tempora/i || $cstr{Rank} =~ /infra octavam|post Octavam Asc|Vigilia Pent/i)
        && $cstr{Rank} !~ /Dominica/i)
      {
        next;    # no superseded Tempora or day within octave can have 1st vespers unless a Sunday
      }

      if (%cstr) {
        my @cr = split(";;", $cstr{Rank});

        unless ($cr[2] < $ranklimit || $cstr{Rule} =~ /No prima vespera/i || $version =~ /1955|196/) {
          push(@comentries, $commemo);
        }
      }
    }
    @ccommemoentries = @comentries;

    # In Occurence (i.e. today): Simplex end after None.
    $ranklimit =
        ($wrank[0] =~ /Dominica|feria|in.*octava/i || $version =~ /cist/i) ? 2
      : $rank >= 6 ? ($version !~ /trident/i ? 4.2 : 3.1)
      : $rank >= 5 ? 2.1
      : 2;
    @comentries = ();

    foreach $commemo (@commemoentries) {

      if ($commemo =~ /tempora/i && (($trank[2] < 2 && $trank[2] != 1.15) || $trank[0] =~ /Rogatio|Quattuor.*Sept/i)) {
        next;    # Feria minor, Rogation days, Q.T. in Sept., and Vigils have no Vespers if superseded
      }
      if (!(-e "$datafolder/Latin/$commemo") && $commemo !~ /txt$/i) { $commemo =~ s/$/\.txt/; }
      %cstr = %{officestring('Latin', $commemo, 0)};

      if (%cstr) {
        my @cr = split(";;", $cstr{Rank});

        unless (($cr[2] < $ranklimit && !($cr[2] == 1.15 || $cr[2] == 2.1 || $cr[2] == 2.99 || $cr[2] == 3.9))
          || $cstr{Rule} =~ /No secunda vespera/i)
        {
          push(@comentries, $commemo);
        }        # sort out Simplex
      }
    }
    @commemoentries = @comentries;
  } else {    # We have 1st Vespers
     # in Concurrence (i.e. today): Duplex I. cl excludes below Duplex II. cl., Duplex II. cl exludes below Duplex; Simplex have no 2nd Vespers
    my $ranklimit =
        ($rank >= 6 && $cwrank[0] !~ /Dominica|feria|in.*octava/i) ? 4.2
      : ($rank >= 5 && $cwrank[0] !~ /Dominica|feria|in.*octava/i) ? 2.99
      : 2;

    # Cist: Festum sermonis excludes only dies infra 8vam communis; iij. Lect. etc. have no 2nd Vespers
    $ranklimit = 2.1 if $rank >= 5 && $cwrank[0] !~ /Dominica|feria|in.*octava/i && $version =~ /cist/i;

    my @comentries = ();
    my %cstr = ();
    @comentries = ();

    foreach $commemo (@commemoentries) {
      if (
           $commemo =~ /tempora/i
        && $trank[2] != 1.15
        && ( $trank[2] < 2
          || $trank[0] =~ /Rogatio|Quattuor.*Sept/i
          || ($trank[0] =~ /infra Octavam (.*)/i && $ctrank[0] =~ /in Octava (.*)/i && $1 eq $2))
      ) {
        next;    # Feria minor and Vigils and dies infra 8vam preceding Die in 8va have no Vespers if superseded
      }
      if (!(-e "$datafolder/Latin/$commemo") && $commemo !~ /txt$/i) { $commemo =~ s/$/\.txt/; }
      %cstr = %{officestring('Latin', $commemo, 0)};

      if (%cstr) {
        my @cr = split(";;", $cstr{Rank});

        unless (($cr[2] < $ranklimit && !($cr[2] == 1.15 || $cr[2] == 2.1 || $cr[2] == 2.99 || $cr[2] == 3.9))
          || $cstr{Rule} =~ /No secunda vespera/i
          || $cr[0] =~ /De VII di|Die VII infra/i)
        {
          push(@comentries, $commemo);
        }    # sort out (Semi-)duplex and infra 8vam communis except for Feria major / Dominica major
      }
    }
    @commemoentries = @comentries;

    # In Occurencce (i.e. tomorrow):
    $ranklimit =
        ($cwrank[0] =~ /Dominica|feria|in.*octava/i) ? ($version !~ /cist/i ? 1.1 : 1)
      : $rank >= 6 ? ($version !~ /trident/i ? 4.2 : $version !~ /cist/i ? 3.1 : 2.2)
      : $rank >= 5 ? 2.2
      : $version !~ /cist/i ? 1.1
      : 1;
    @comentries = ();

    foreach $commemo (@ccommemoentries) {
      if (!(-e "$datafolder/Latin/$commemo") && $commemo !~ /txt$/i) { $commemo =~ s/$/\.txt/; }
      %cstr = %{officestring('Latin', $commemo, 1)};

      if (
        (
          $commemo =~ /tempora/i || ($cstr{Rank} =~ /infra octavam/i
            && $cwrank[0] !~ /infra octavam/i
            && $srank[0] !~ /In Commemoratio.*Defunctorum/)
        )
        && $cstr{Rank} !~ /Dominica/i
      ) {
        next;    # no superseded Tempora or day within octave can have 1st vespers unless a Sunday
      }

      if (%cstr) {
        my @cr = split(";;", $cstr{Rank});

        unless (
             $cr[2] < $ranklimit
          || $cstr{Rule} =~ /No prima vespera/i
          || ($version =~ /1955|196/ && $cstr{Rank} !~ /Dominica/i)
          || ( $cstr{Rank} =~ /Feria|Sabbato|Vigilia|Quat[t]*uor Temp/i
            && $cstr{Rank} !~ /in Vigilia Epi|in octava|Dominica/i)
        ) {
          push(@comentries, $commemo);
        }
      }
    }
    @ccommemoentries = @comentries;
  }
}

#*** extract_common($common_field, $office_rank)
# Extracts the type and filename of a common referenced by an
# expression of the form used in rank lines. $common_field is this
# expression, and $office_rank is the rank of the corresponding office.
# Returns respectively the type ('ex' or 'vide') and the filename.
sub extract_common {
  my ($common_field, $office_rank, $version, $paschal_tide) = @_;

  # These shadow globals.
  my ($communetype, $commune);
  our ($datafolder);

  if ($common_field =~ /^(ex|vide)\s*(?!Sancti)((?:[a-z\s]*\/)?C[0-9]+[a-z]*\-*[123]*)/i) {

    # Genuine common.
    $communetype = $1;
    $commune = $2;

    if ($paschal_tide) {
      my $divfolder = $datafolder;
      $divfolder =~ s/missa/horas/g if $commune =~ /C\d(?![3-9])[a-z]?/;
      my $paschal_fname = "$divfolder/Latin/" . subdirname('Commune', $version) . "$commune" . 'p.txt';
      my $temp_fname = $paschal_fname;    # temp_fname solution to be removed again once CommuneCist is filled
      $temp_fname =~ s/Cist/M/;
      $commune .= 'p' if -e $paschal_fname || -e $temp_fname;
    }
    $commune = subdirname('Commune', $version) . "$commune.txt" if ($commune);
  } elsif ($common_field =~ /(ex|vide)\s*Sancti(?:M|OP|Cist)?\/(.*)\s*$/i) {

    # Another sanctoral office used as a pseudo-common.
    $communetype = $1;
    $commune = subdirname('Sancti', $version) . "$2.txt";
    $communetype = 'ex' if ($version =~ /Trident/i);
  } elsif ($common_field =~ /(ex|vide)\s*(.*)\s*$/i) {
    $communetype = $1;
    my $name = $2;
    $name =~ s/Tempora(?:M|OP|Cist)?\///i;    # ensure consistency also for Monastic

    if ($name !~ /Sancti|Commune/i) {
      $commune = subdirname('Tempora', $version) . "$name.txt";
    } else {
      $commune = "$name.txt";
    }
    $communetype = 'ex' if ($version =~ /Trident/i);
  }
  return ($communetype, $commune);
}

#*** emberday
# return 1 if emberday, 0 otherwise
# used $dayofweek, $dayname[0] season and week,
# for September the weekday office
sub emberday {

  # globals readonly
  our ($day, $month, $year, @dayname, %winner, %commemoratio, %scriptura);

  my $dayofweek = day_of_week($day, $month, $year);
  if ($dayofweek < 3 || $dayofweek == 4) { return 0; }
  if ($dayname[0] =~ /Adv3|Quad1|Pasc7/i) { return 1; }
  if ($month != 9) { return 0; }

  if ($winner{Rank} =~ /Quat[t]*uor/i || $commemoratio{Rank} =~ /Quat[t]*uor/i || $scriptura{Rank} =~ /Quat[t]*uor/i) {
    return 1;
  }

  return 0;
}

#*** gettoday($flag)
#get the currend date in mm-dd-yyy format
# flag is set only for primary call for the standalone version
# for the web version javascrip function obtains the user's date
sub gettoday {
  my $flag = shift;
  if (our $browsertime && !$flag) { return $browsertime; }
  my @date = localtime(time());
  my $month = $date[4] + 1;
  my $day = $date[3];
  my $year = $date[5] + 1900;
  return "$month-$day-$year";
}

sub setsecondcol {

  # globals readonly
  our ($winner, $commemoratio, $commune, $scriptura);
  our ($lang1, $lang2, $vespera, $cvespera);
  our (%winner, %commemoratio, %commune, %scriptura);

  # globals set/mod here
  our (%winnerL, %commemoratioL, %communeL, %scripturaL) = () x 4;
  our (%winner2, %commemoratio2, %commune2, %scriptura2) = () x 4;

  # Set hashes for second column
  %winner2 = %{officestring($lang2, $winner, $winner =~ /tempora/i && $vespera == 1)} if $winner;
  %commemoratio2 = %{officestring($lang2, $commemoratio, $commemoratio =~ /tempora/i && $cvespera == 1)}
    if $commemoratio;
  %commune2 = %{officestring($lang2, $commune)} if $commune;
  %scriptura2 = %{officestring($lang2, $scriptura)} if $scriptura;

  # Set Latin hashes
  if ($lang1 eq 'Latin') {
    %winnerL = %winner;
    %commemoratioL = %commemoratio;
    %communeL = %commune;
    %scripturaL = %scriptura;
  } elsif ($lang2 eq 'Latin') {
    %winnerL = %winner2;
    %commemoratioL = %commemoratio2;
    %communeL = %commune2;
    %scripturaL = %scriptura2;
  } else {
    %winnerL = %{officestring('Latin', $winner, $winner =~ /tempora/i && $vespera == 1)} if $winner;
    %commemoratioL = %{officestring('Latin', $commemoratio, $commemoratio =~ /tempora/i && $cvespera == 1)}
      if $commemoratio;
    %communeL = %{officestring('Latin', $commune)} if $commune;
    %scripturaL = %{officestring('Latin', $scriptura)} if $scriptura;
  }
}

#*** precedence()
# get date, rank, winner, preloads hashes
sub precedence {

  # globals sets here
  our ($winner, $commemoratio, $commemoratio1, $commune, $scriptura) = ('') x 5;
  our (%winner, %commemoratio, %commemoratio1, %commune, %scriptura) = () x 5;
  our (@dayname, @tomorrowname) = () x 2;
  our ($month, $day, $year) = ('') x 3;
  our ($rule, $communerule, $communetype, $laudes, $transfervigil) = ('') x 5;
  our ($C10, $duplex) = ('') x 2;

  our ($antecapitulum, $antecapitulum2) = ('') x 2;
  our ($tname, $sname, $sanctoraloffice, $ctname, $csname, $csanctoraloffice) = ('') x 6;
  our (@trank, @srank, @ctrank, @csrank, @commemoentries, @ccommemoentries) = () x 6;
  our (%tempora, %saint, %ctempora, %csaint) = () x 2;

  # globals read only
  our ($hora, $version, $missa, $missanumber, $votive, $lang1, $lang2, $dioecesis);
  our ($vespera, $cvespera, $tvesp, $svesp, $rank);
  our $datafolder;

  # set global date
  our ($date1) = shift || strictparam('date') || strictparam('date1');
  if (!$date1 || $votive =~ /hodie/) { $date1 = gettoday(); }
  $date1 =~ s/\//\-/g;
  ($month, $day, $year) = split('-', $date1);

  if ($month < 1 || $month > 12 || $day < 1 || $day > 31) {
    error("Wrong date $date1 using today");
    $date1 = gettoday();
    ($month, $day, $year) = split('-', $date1);
  } elsif (sprintf("%04d%02d%02d", $year, $month, $day) < '15821015') {
    error("Date $date1 is before Gregorian calendar using today.");
    $date1 = gettoday();
    ($month, $day, $year) = split('-', $date1);
  }
  if (!$date1) { ($month, $day, $year) = split('-', gettoday()); }

  our $dayofweek = day_of_week($day, $month, $year);
  @dayname = (getweek($day, $month, $year, 0, $missa), '', '');

  $C10 = 'C10';

  $C10 .=
      ($dayname[0] =~ /Adv/i) ? 'a'
    : ($month == 1 || ($month == 2 && $day == 1)) ? 'b'
    : ($dayname[0] =~ /(Epi|Quad)/i) ? 'c'
    : ($dayname[0] =~ /Pasc/i) ? 'Pasc'
    : '';

  ### Get the relevant Office and Commemorations
  if ($hora =~ /vespera|completorium/i) {
    concurrence($day, $month, $year, $version, $dioecesis);
  } else {
    occurrence($day, $month, $year, $version, $dioecesis, 0);
  }

  $duplex = 0;

  if ($dayname[1] && $dayname[1] !~ /duplex/i) {
    $duplex = 1;
  } elsif ($dayname[1] =~ /semiduplex/i) {
    $duplex = 2;
  } else {
    $duplex = 3;
  }
  $rule = $communerule = '';

  if ($lang1 =~ /gabc/i || $lang2 =~ /gabc/i) {

    # GABC: set ChantTone depending on the solemnity of the day
    our $chantTone;
    setChantTone();
  }

  if ($winner) {
    if ($missa && $missanumber) {
      my $wm = $winner;
      $wm =~ s/\.txt/m$missanumber\.txt/i;
      if ($missanumber && (-e "$datafolder/Latin/$wm")) { $winner = $wm; }
    }
    my $flag = ($winner =~ /tempora/i && $vespera == 1) ? 1 : 0;
    %winner = %{officestring($lang1, $winner, $flag)};

    # In the feriae where the octave of the Epiphany used to be, the
    # Mass is of the Epiphany ('Ecce advenit') before the Sunday, and
    # of I. Sunday after the Epiphany ('In excelso throno') afterwards.
    if ( $version =~ /19(?:55|6)/
      && $missa
      && $dayname[0] =~ /Epi1/i
      && $winner =~ /01\-([0-9]+)/
      && $1 < 13
      && $dayofweek != 0)
    {
      $communetype = 'ex';
      $commune = 'Tempora/Epi1-0a.txt';
    }
    $rule = $winner{Rule};

    if ($winner =~ /12-28/ && $dayofweek == 0) {
      $rule =~ s/no Te Deum//;
    }
  }

  if ($version !~ /196/ && exists($winner{'Oratio Vigilia'}) && $dayofweek != 0 && $hora =~ /Laudes/i) {
    $transfervigil = $winner;
  }

  # Restrict/Add commemorations
  if ($winner =~ /Sancti/ && $rule =~ /Tempora none/i) {
    $commemoratio = $scriptura = $dayname[2] = '';
    @commemoentries = ();
  }

  if ($version !~ /1960/ && $hora =~ /Vespera/ && $month == 1 && $day == 3 && $dayofweek == 6) {
    $commemoratio1 = 'Sancti/01-04.txt';
  }

  if ($version =~ /1960/ && $winner{Rule} =~ /No Sunday commemoratio/i && $dayofweek == 0) {
    $commemoratio = $commemoratio1 = $dayname[2] = '';
    @commemoentries = ();
  }

  if ($commemoratio) {
    my $flag = ($commemoratio =~ /tempora/i && $tvesp == 1) ? 1 : 0;
    %commemoratio = %{officestring($lang1, $commemoratio, $flag)};

    if ($version =~ /1960/ && $winner{Rule} =~ /Festum Domini/ && $commemoratio{Rule} =~ /Festum Domini/i) {
      $commemoratio = '';
      %commemoratio = {};
      $dayname[2] = '';
      @commemoentries = ();
    }

    if ($version =~ /196/ && $commemoratio =~ /06-28r?/i && $dayofweek == 0) {
      $commemoratio = '';
      %commemoratio = {};
      $dayname[2] = '';
      @commemoentries = ();
    }

    if ($vespera == $svesp && $vespera == 1 && $cvespera == 3 && $commemoratio{Rule} =~ /No second Vespera/i)
    {    # should be obsolte already
      $commemoratio = '';
      %commemoratio = {};
      $dayname[2] = '';
      @commemoentries = ();
    }
  }

  # only short readings in monastic summer
  $scriptura = ''
    if ( $version =~ /monastic/i
      && $scriptura =~ /(?:Pasc|Pent)/
      && $month < 11
      && $dayname[1] !~ /Vigilia/
      && $dayofweek > 0);

  if ($scriptura) {
    %scriptura = %{officestring($lang1, $scriptura)};

    if (!$dayname[2] && !$dayname[3] && $scriptura !~ /Nat0[12345]/) {
      $dayname[3] = "Scriptura: $scriptura{Rank}  $scriptura";
      $dayname[3] =~ s/;;.*//s;
    }
  }

  # no transfervigil if emberday
  if (emberday()) {
    $transfervigil = '';
  }

  if ($commune) {
    %commune = %{officestring($lang1, $commune)};

    # XXX: this should moved where Responsories are in use
    if (exists($commune{Responsory7c})) {
      my @a = split("\n", $commune{Responsory7});
      my @b = split("\n", $scriptura{Responsory1});

      if ($a[0] =~ /$b[0]/i) {
        $commune{Responsory7} = $commune{Responsory7c};
      }
    }

    if ($commune =~ /C10/) {
      $rule .= "ex $C10";
      $rule =~ s/Oratio Dominica//gi;
      $winner{Rank} = "Sanctæ Mariæ Sabbato;;Simplex;;1.3;;ex $C10";
    }

    if ($winner{Rank} =~ /\;\;ex\s/
      || ($version =~ /Trident/i && $winner{Rank} =~ /\;\;(ex|vide)/i && $duplex > 1))
    {
      $communerule = $commune{Rule};
    }
  }

  if (my $vtv = $votive ne 'Hodie' ? $votive : '') {
    if ($vtv =~ /C12/i) {

      # C12: Officium parvum BMV
      # Redirection for Advent, Nativitytide (post partum), and post Septuag.
      unless ($version =~ /cist/i) {
        if ( ($month == 12 && ($day == 24 && $hora =~ /Vespera|Completorium/ || ($day > 24)))
          || $month == 1
          || ($month == 2 && $day < 3))
        {
          $vtv = 'C12N';
        } elsif ($dayname[0] =~ /adv/i || ($winner =~ /03-25/i && $version !~ /Praedicatorum/)) {
          $vtv = 'C12A';
        } elsif ($dayname[0] =~ /(Quadp|Quad)/i && $version !~ /Praedicatorum/) {
          $vtv = 'C12Q';
        }
      }
      $commemoratio = $commemoratio1 = $cwinner = $scriptura;
      %commemoratio = %commemoratio1 = %cwinner = %scriptura;
      @commemoentries = @ccommemoentries = ();
    } else {

      # Redirections for Sanctæ Mariæ Sabbato (Votiva)
      $vtv = $C10 if $vtv =~ /C10/i;

      # Redirections for Paschaltide and Votive offices
      $vtv .= 'p' if ($dayname[0] =~ /Pasc/ && $vtv =~ /C[1-3](?!\d)/);   # Enable Commune T.P.
      $vtv =~ s/^V/Votiva\/V/;                                            # Re-direct to subdirectory for Votive offices

      if ($commemoratio =~ /Tempora/) {

        # Keep the 9th lesson from the Sunday or Feria (typically in Lent)
        push(@commemoentries, $winner);
      } else {

        # Put the Sanctoral winner of the day as first to be commemorated.
        unshift(@commemoentries, $winner);
        $commemoratio = $winner;
        %commemoratio = %winner;
      }
    }

    # Update winner, rule, and rank information
    $winner = subdirname('Commune', $version) . "$vtv.txt";
    %winner = %{setupstring($lang1, $winner)};
    $rule = $winner{Rule};
    $rule =~ s/no Te Deum/Feria Te Deum/ if $commune =~ /C11/;

    if ($winner{Rank}) {
      my @vrank = split(';;', $winner{Rank});
      $rank = $vrank[2];
      $duplex = $vrank[1] !~ /duplex/i ? 1 : $vrank[1] =~ /semiduplex/i ? 2 : 3;
    }

    if ($vtv =~ /C12/i) {
      $commune = subdirname('Commune', $version) . "C11.txt";
      $communetype = 'ex';
      %commune = %{setupstring($lang1, $commune)};
    } else {

      if ($vtv !~ /Votiva|C10/ && $rank < 3) {

        if ($version =~ /Trident|Divino/i) {

          # Make Votive Matutinum fully Sanctoral (Duplex majus, 3 Nocturns) irrespective of rank of the day
          $rule .= "\n" . ($version =~ /Monastic/i ? '12' : '9') . ' lectiones' unless $rule =~ /(?:9|12) lectiones/i;
          $rank = 4.91;
          $duplex = 3;
        } elsif ($version =~ /196/) {

          # Make Votive behave like I. classis such that we still provide access to the full Commune
          $rank = 6;
          $duplex = 3;
          $rule .= "\n" . ($version =~ /Monastic/i ? '12' : '9') . ' lectiones' unless $rule =~ /(?:9|12) lectiones/i;
        }
      }

      # Self-referencing of Commune to safeguard "getproprium" function
      $commune = $winner;
      $communetype = 'ex';
      %commune = %winner;
    }
    $dayname[1] = $winner{Officium};
    $dayname[2] = '';
  }

  # Choose the appropriate scheme for Lauds. Roughly speaking, penitential days
  # have Lauds II and others have Lauds I, although for the Tridentine rubrics
  # only the Sundays of Septuagesima and Lent have a sort of "Lauds II", with
  # all other days being unambiguous.
  if ($version =~ /Trident/i) {
    $laudes =
      ($dayname[0] =~ /Quad/i && $dayofweek == 0 && $winner =~ /Tempora/i)
      ? 2
      : '';
  } else {
    $laudes = (
        (
          (
               ($dayname[0] =~ /Adv/i && $dayofweek != 0)
            || $dayname[0] =~ /Quad/i
            || (emberday() && $dayname[0] !~ /Pasc/)
          )
          && $winner =~ /tempora/i
          && $winner{Rank} !~ /(Beatæ|Sanctæ) Mariæ/i
        )
        || $rule =~ /Laudes 2/i
        || ($winner{Rank} =~ /vigil/i && $version !~ /19(?:55|60)/ && $rule !~ /Psalmi Dominica/)
      )
      ? 2
      : 1;
  }
  if ($missa && $winner{Rank} =~ /Defunctorum/) { $votive = 'Defunct'; }
}

#*** climit1960($commemoratio)
# returns 1 if commemoratio is allowed for 1960 rules
sub climit1960 {
  my $c = shift;
  if (!$c) { return 0; }

  # read only globals
  our ($version, $datafolder, $winner, $hora, $rank);

  if ($version !~ /196/ || $c !~ /sancti/i) { return 1; }

  # Subsume commemoration in special case 7-16 with Common 10 (BVM in Sabbato)
  return 0 if $c =~ /7-16/ && $winner =~ /C10/;
  my %w = %{setupstring('Latin', $winner)};
  if ($winner !~ /tempora|C10/i) { return 1; }
  my %c = %{setupstring('Latin', $c)};
  my @r = split(';;', $c{Rank});

  if ($w{Rank} =~ /Dominica/i) {
    if (($hora !~ /(Vespera|Completorium)/i && $r[2] >= 5) || $r[2] >= 6) { return 1; }
    if ($hora =~ /Laudes/i && $r[2] >= 5 && $rank < 6) { return 1; }
  } elsif ($r[2] >= 6) {
    return 1;
  } elsif ($r[2] > 1) {
    return 2;
  }
  return 0;
}

#*** setheadline();
# returns the winner name and rank, in $lang1
sub setheadline {
  our (%winner, $lang1);

  if ($lang1 =~ /gabc/i) {

    # GABC: If Chant is selected as the main language (in options) display ChantTone in Headline
    our $chantTone;
    $winner{Rank} =~ /^(?<officium>.*?)\;/;
    return ($+{'officium'} || $winner{Rank}) . " ~ " . rankname($lang1) . " : Tonus $chantTone";
  }

  $winner{Rank} =~ /^(?<officium>.*?)\;/;
  ($+{'officium'} || $winner{Rank}) . " ~ " . rankname($lang1);
}

#*** rankname($lang);
# returns the rank, in $lang
sub rankname {
  my $lang = shift;

  # read only globals
  our ($rank, $winner, $commune, $version, $day, $month, $year, $dayofweek, $hora);

  my %latwinner = our %winnerL || %{setupstring('Latin', $winner)};
  my $latname = $latwinner{Rank} =~ s/\;\;.*//r;
  my %t = %{setupstring($lang, 'Psalterium/Comment.txt')};
  my @ranktable = split("\n", $t{Festa});
  my $rankname;

  if ( ($latname !~ /(?:Die|Feria|Sabbato|^In Octava)/i)
    && ($winner !~ /Pasc[07]-[1-6]/ || $dayofweek == 0))
  {
    my $i = $rank;
    $i = 5
      if $version =~ /196/ && $winner =~ /Pasc5-3/;  # II. classis - Vigilia Asc, ranked 4.95 to yield to II. cl. feasts

    if ($version =~ /19(?:55|6)/ && $winner !~ /Pasc5-3/ && $latname =~ /feria/i) { $i = 0 }    # 'Feria';
    if ($latname =~ /Sanctæ Fami/i && $version !~ /196/) { $i = 4; }                            # Duplex majus
    if ($latname =~ /Defunctorum/i && $version !~ /196/) { $i = 3; }                            # Duplex

    $rankname = $ranktable[$i];

    if ($latname =~ /Vigilia Epi/i) {
      if ($version =~ /cist/i) {
        $rankname = $t{Vigilia};
        $rankname .= $dayofweek ? $t{privilegiata} : $ranktable[2];
      } else {
        $rankname = $ranktable[2];    # Semiduplex
        $rankname .= " $t{Vigilia} II. $t{classis}" unless $version =~ /Trident/;
      }
    } elsif ($latname =~ /^In Vigilia/i && $rank <= 2.5) {
      $rankname = $version =~ /cist/i ? $t{Vigilia} : $ranktable[1];    # Simplex
    }

    if ($latname =~ /Dominica/i && $version !~ /196/) {
      my @sundaytable = split("\n", $t{Dominicae});
      local $_ = getweek($day, $month, $year, $dayofweek == 6 && $hora =~ /(?:Vespera|Completorium)/);
      my $i = (/Pasc[017]/ || /Pent01/)
        ? 0                                                             # 'Duplex I. classis'
        : (/Adv1|Quad[1-6]/) ? 1                                        # 'Semiduplex Dominica I. classis'
        : (/Adv[2-4]|Quadp/) ? 2                                        # 'Semiduplex Dominica II. classis'
        : (/Epi[1-6]|Pent[22-23]/ && $dayofweek && !($dayofweek == 6 && $hora =~ /(?:Vespera|Completorium)/))
        ? 3                                                             # 'Semiduplex Dominica anticipata'
        : 4;                                                            # 'Semiduplex Dominica minor';
      $i = 2 if $version =~ /Trident/ && /Quad[2-4]/;                   # 'Semiduplex Dominica II. classis'
      $rankname = $sundaytable[$i];

      if ($version =~ /cist/i) {
        $rankname = $ranktable[6] if $version =~ /cist/i && /Pasc[07]i/;
        $rankname = $ranktable[5] if $version =~ /cist/i && /Pent01/;
        $rankname =~ s/Duplex /Dominica /;
        $rankname =~ s/Semiduplex //;
      }
    }
  } elsif ($commune =~ /C10/) {    # Can't use winner due 9/13/2025 DA
    $rankname = $ranktable[1];     # Simplex - BMV Sabbato
  } elsif ($version =~ /196/ && $winner =~ /Pasc[07]-[1-6]/) {
    $rankname = "$t{'Dies Octavæ'} I. $t{classis}";    # Paschal & Pentecost Octave post 1960
  } elsif ($version =~ /196/ && $winner =~ /Pasc6-6/) {
    $rankname = $ranktable[6];                         # I. classis - Vigilia Pentecostes
  } elsif ($version =~ /196/ && $winner =~ /Pasc5-3/) {
    $rankname = $ranktable[5];                         # II. classis - Vigilia Asc
  } elsif ($version =~ /196/ && $month == 12 && $day > 16 && $day < 25 && $dayofweek) {
    $rankname = $ranktable[5];                         # II. classis - Week before Christmas
  } elsif ($version =~ /cist/i && $winner =~ /Pasc[07]-[1-6]/) {
    $rankname = ($rank =~ 7) ? $ranktable[4] : $ranktable[1];    # Paschal & pentecost Octave pre 1960
  } elsif ($version !~ /196/ && $winner =~ /Pasc[07]-[1-6]/) {    # Paschal & pentecost Octave pre 1960
    $rankname = ($rank =~ 7)
      ? $ranktable[7]                                             # 'Duplex I. classis'
      : ($version =~ /1955/) ? $ranktable[3]                      # 'Duplex'
      : $ranktable[2];                                            # 'Semiduplex';
  } elsif ($version =~ /1955/ && $winner =~ /Pasc6-6/) {    #  Vigilia Pentecostes
    $rankname = $ranktable[3];                              # 'Duplex'
  } elsif ($version =~ /Trident/ && $latname =~ /^In Octava/i) {
    my $i = $version =~ /cist/i ? 2 : 3;
    $rankname = $ranktable[$i];                             # 'Duplex/xij.L.' - all other Octaves pre Divino
  } elsif ($version =~ /Trident/ && $latname =~ /infra Octavam|post Octavam Asc|Vigilia Pent/i) {
    my $i = $version =~ /cist/i ? 1 : 2;
    $rankname = $ranktable[$i];                             # 'Semiduplex/iij.L.' - all other Octaves pre Divino
  } elsif ($version =~ /Divino/ && $latname =~ /^In Octava|infra Octavam|post Octavam Asc|Vigilia Pent/i) {
    $rankname = ($rank < 2)
      ? $ranktable[1]                                                                              # 'Simplex'
      : ($rank < 3 && ($latname !~ /Asc|Nat|Cord/i || $latname =~ /post|Joan/)) ? $ranktable[2]    # 'Semiduplex'
      : ($rank < 3) ? "$ranktable[2] III. $t{ordinis}"                # 'Semiduplex III. ordinis'
      : ($rank < 5 && $latname !~ /Asc|Nat|Cord/i) ? $ranktable[4]    # 'Duplex majus'
      : ($rank < 5) ? "$ranktable[4] III. $t{ordinis}"                # 'Duplex majus III. ordinis'
      : ($rank < 5.61) ? "$ranktable[2] II. $t{ordinis}"              # 'Semiduplex II. ordinis'
      : ($rank < 6.5) ? "$ranktable[4] II. $t{ordinis}"               # 'Duplex majus II. ordinis'
      : "$ranktable[2] $t{Vigilia} I. $t{classis}";                   # 'Semiduplex Vigilia I. classis'
  } elsif ($version !~ /196/ && $winner =~ /07-04/ && $dayofweek > 0) {
    $rankname = ($rank =~ 7) ? 'Duplex I. classis' : 'Semiduplex';    # TODO: what is this? Independecne Day????
  } else {    # Default for Ferias
    if ($version !~ /196/) {
      my @feriatable = split("\n", $t{Feriae});
      $rankname = $feriatable[$rank == 1.15 ? 2 : $rank];
    } else {    # $version =~ /196/  # $rank == 4.9 Quattor
      $rankname = $ranktable[$rank == 4.9 ? 5 : $rank];
    }
  }

  $rankname =~ s/\n//gr;
}

# GABC: captures the appropriate chant types for GABC Common Tones
# the function is modeled from setheadline(), hence its clumsy look and feel
sub setChantTone {

  my %latwinner = our %winnerL || %{setupstring('Latin', $winner)};
  my @rankLat = split(';;', $latwinner{Rank});
  my $name = $rankLat[0];
  my $rank = $rankLat[2];

  # read only globals
  our (%winner, $winner, @dayname, $version, $day, $month, $year, $dayofweek, $hora, $rule, $commune, @commemoentries);

  our $chantTone = 'ferialis';

  if ( ($name !~ /(?:Die|Feria|Sabbato|^In Octava)/i)
    && ($dayname[0] !~ /Pasc[07]/i || $dayofweek == 0 || $name !~ /Pasc|Pent/i))
  {
    # On all feasts except during the Octaves of Easter and Pentecost
    # Mapping of Solemnity to ChantTones (Antiphonale Monasticum, 1934)
    #   dpx I. cl.  => solemnis
    #   dpx II. cl. => minus solemnis
    #   dpx maj.    => festivus major
    #   dpx         => festivus
    #   sdx         => festivus minor
    #   spx         => simplicis
    my @tradtable = (
      'ferialis', 'simplicis', 'festivus minor', 'festivus',
      'festivus major', 'minus solemnis', 'solemnis', 'solemnis',
    );

    # Mapping of Solemnity to ChantTones (Liber Usualis 1961):
    #   I. cl.      => solemnis
    #   II. cl.     => festivus
    #   III. cl.    => festivus minor
    #   IV. cl.     => ferialis
    my @newtable = (
      'none', 'ferialis',
      'festivus minor',
      'festivus minor',
      'festivus minor',
      $version =~ /Barroux/ ? 'festivus major' : 'festivus',
      'solemnis', 'solemnis',
    );

    $chantTone = ($version !~ /196/) ? $tradtable[$rank] : $newtable[$rank];

    if ($version =~ /19(?:55|60)/ && $winner !~ /Pasc5-3/i && $dayname[1] =~ /feria/i) { $chantTone = 'ferialis'; }

    if ($version =~ /1570/i) { $chantTone =~ s/ major//; }    # no Duplex majus yet in 1570

    if ($name =~ /Vigilia Epi/i) {
      $chantTone = 'festivus minor';                          # tamquam Semiduplex
    } elsif ($name =~ /Vigilia|Quattuor/i) {
      $chantTone = 'ferialis major';
    } elsif ($name =~ /Sanctæ Fami/i && $version !~ /196/) {
      $chantTone = 'festivus major';                          # tamquam dpx majus
    }

    if ($name =~ /Dominica/i) {

      # Mapping of Solemnity to ChantTones
      # Dominicæ:
      #   Pascha      => resurrectionis
      #   dpx I. cl.  => solemnis
      #   T. P.       => paschalis
      #   major       => dominicalis major
      #   infra 8vam  => festivus 8vam priv || festivus minor
      #   minor       => dominicalis minor
      local $_ = getweek($day, $month, $year, $dayofweek == 6 && $hora =~ /Vespera|Completorium/i);
      $chantTone =
          (/Pasc0/i) ? 'resurrectionis'
        : (/Pasc7|Pent01/i) ? 'solemnis'
        : (/Pasc[1-6]/i) ? 'paschalis'
        : (/(Adv[1-4]|Quad[1-6])/i) ? 'dominicalis major'
        : (/Nat/i) ? 'festivus minor'
        : (/Epi1|Pent02/i && $version !~ /19(?:55|6)/) ? 'festivus 8vam priv'
        : 'dominicalis minor';
    }
  } elsif ($version =~ /196/ && $winner =~ /Pasc6-6/) {
    $chantTone = 'paschalis';    # Vigilia Pentecostes
  } elsif ($rule =~ /C10/) {
    $chantTone = 'BMV sabbato';    # BMV Sabbato
  } elsif ($version !~ /196/ && $dayname[0] =~ /Pasc0/i && $dayofweek > 0) {
    $chantTone = ($rank =~ 7) ? 'resurrectionis' : 'paschalis';    # Paschal Octave
  } elsif ($version !~ /196/ && $dayname[0] =~ /Pasc7/i && $dayofweek > 0) {
    $chantTone = ($rank =~ 7) ? 'solemnis' : 'paschalis';          # Pentecost Octave
  } elsif ($version =~ /trid/i && $name =~ /^In Octava(?! Asc)/i) {
    $chantTone = 'festivus';                                       # Dies Octavae pre-Divino
  } elsif ($version =~ /trid/i && $name =~ /in.* Octavam? Asc|post Octavam Asc|Vigilia Pent/i) {
    $chantTone = 'paschalis';                                      # Ascensiontide pre-Divino
  } elsif ($version =~ /trid/i && $name =~ /infra Octavam/i) {
    $chantTone = 'festivus minor';                                 # all other Octaves pre Divino
  } elsif ($version =~ /Divino/ && $name =~ /^In Octava|infra Octavam|post Octavam Asc|Vigilia Pent/i) {
    $chantTone = ($rank < 2)
      ? 'festivus minor'                                           # etiam in octava simplici
      : ($rank < 3 && $name !~ /Asc|Nat|Cord/i || $name =~ /post|Joan/) ? 'festivus minor'
      : ($rank < 3 && $name !~ /Asc/i) ? 'festivus 8vam priv'
      : ($rank < 3) ? 'paschalis'
      : ($rank < 5 && $name !~ /Asc|Nat|Cord/i) ? 'festivus major'
      : ($rank < 5) ? (($name =~ /Asc/i) ? 'paschalis' : 'festivus major')
      : ($rank < 5.61) ? 'festivus 8vam priv'                      # infra 8vam Epi & CC
      : ($rank < 6.5) ? 'festivus major'                           # dies 8va   Epi & CC
      : 'paschalis';
  } else {    # Default for Ferias
    if ($version !~ /196/) {
      $chantTone =
        ($rank < 2) ? 'ferialis' : ($rank < 3) ? 'ferialis major' : ($rank < 5) ? 'ferialis major' : 'ferialis major';
    } else {
      $chantTone = ($dayname[0] =~ /Adv|Quad(?!p)/i || $rank > 3) ? 'ferialis major' : 'ferialis';   #$ranktable[$rank];
    }
  }

  my $commemostring = join('\n', @commemoentries);

  if (
    (
         $commune =~ /C11/i
      || ($name =~ /(?:Beat|Sanct)(?:ae|æ) Mari/ && $name !~ /Vigil|Sabbato/i)
      || $commemostring =~ /bmv/
    )
    && $chantTone !~ /solemnis/i
  ) {

    # Feasts and Octaves of the Blessed Virgin except Sabbato BMV
    $chantTone = 'festivus BMV';
  } elsif ($winner =~ /tempora/i && $dayname[0] =~ /Pasc/i && $chantTone =~ /ferialis/i) {

    #  if Feria / Octava T.P. => paschalis
    $chantTone = 'paschalis';
  }
  return "$chantTone";
}

sub subdirname {
  my ($subdir, $version) = @_;
  return "${subdir}Cist/" if $version =~ /Cisterciensis/;
  return "${subdir}M/" if $version =~ /^Monastic/;
  return "${subdir}OP/" if $version =~ /^Ordo Praedicatorum/;
  "$subdir/";
}

sub nomatinscomm {
  my $w = shift;
  my %w = %$w;
  if ($w{Rule} =~ /9 lectiones/i && exists($w{Responsory9})) { return 1; }
  if ($w{Rule} !~ /9 lectiones/i && exists($w{Responsory3})) { return 1; }
  return 0;
}

#*** nooctnat()
# returns 1 for 1960/1955 not Christmas Octave days
sub nooctnat {
  our $version =~ /19(?:55|6)/ && (our $month < 12 || our $day < 25);
}

# Latin spelling variety in versions
sub spell_var {
  my $t = shift;
  our $version;

  if ($version =~ /196/) {

    # substitute i for j
    # but not in html tags!
    my @parts = split(/(<[^<>]*>)/, $t);

    foreach (@parts) {
      next if /^</;
      tr/Jj/Ii/;
      s/H\-Iesu/H-Jesu/g;
      s/er eúmdem/er eúndem/g;
    }
    $t = join('', @parts);
  } else {
    $t =~ s/Génetrix/Génitrix/g;
    $t =~ s/Genetrí/Genitrí/g;
    $t =~ s/(I|i)ntellég/$1ntellíg/g if $version =~ /cist/i;
    $t =~ s/(I|i)ntélleg/$1ntéllig/g if $version =~ /cist/i;
    $t =~ s/\bco(t[ií]d[ií])/quo$1/g;
    $t =~ s/(allelú)ja/$1ia/gi if $version =~ /cist/i;
    $t =~ s/(c)(æ|ae)l/$1œl/gi if $version =~ /cist/i;
    $t =~ s/(c)([aá]r[ií])(t|ss)/$1h$2$3/gi if $version =~ /cist/i;
    $t =~ s/>([aá]r[ií])(t|ss)/>h$1$2/gi if $version =~ /cist/i;
    $t =~ s/>aríssim/>haríssim/gi if $version =~ /cist/i;
    $t =~ s/\b(pro|pró|ab|ad|e)(i|í)ci/$1j$2ci/gi if $version =~ /cist/i;
  }
  return $t;
}

#*** papal_commem_rule($rule)
#	Determines whether a rule contains a clause for a commemorated Pope.
#	Returns a list ($class, $name), as for papal_rule.
sub papal_commem_rule($) {
  return papal_rule(shift, (commemoration => 1));
}

#*** papal_rule($rule, %params)
#	Determines whether a rule contains a clause for the office of a
#	Pope. If $params{'commemoration'} is true, a commemorated Pope
#	(only) is checked for; otherwise, only in the office of the day.
#
#	Returns a list ($plural, $class, $name), where $plural is true if
#	the office is of several Popes; $class is 'C', 'M' or 'D' as the
#	Pope is a confessor, doctor or martyr, respectively; and $name is
#	the name(s) of the Pope(s). The empty list is returned if there is
#	no match.
sub papal_rule($%) {
  my ($rule, %params) = @_;
  my $classchar = $params{'commemoration'} ? 'C' : 'O';
  return ($rule =~ /${classchar}Papa(e)?([CMD])=(.*?);/i);
}

#*** papal_prayer($lang, $plural, $class, $name[, $type])
#	Returns the collect, secret or postcommunion from the Common of
#	Supreme Pontiffs, where $lang is the language; $plural, $class and
#	$name are as returned by papal_rule; and $type optionally specifies
#	the key for the template (otherwise, it will be 'Oratio').
sub papal_prayer($$$$;$) {
  my ($lang, $plural, $class, $name, $type) = @_;
  $type ||= 'Oratio';

  # Get the prayer from the common.
  my (%common, $num);
  our ($missa, $version);

  if ($missa) {
    %common = %{setupstring($lang, subdirname('Commune', $version) . "C4b.txt")};
    $num = $plural && $type eq 'Oratio' ? 91 : '';
  } else {
    %common = %{setupstring($lang, subdirname('Commune', $version) . "C4.txt")};
    $num = $plural ? 91 : 9;
  }
  my $prayer = $common{"$type$num"};

  # Fill in the name(s).
  $prayer =~ s/ N\.([a-z ]+N\.)*/ $name/;

  # If we're not a martyr, get rid of the bracketed part; if we are,
  # then just get rid of the brackets themselves.
  if ($class !~ /M/i) {
    $prayer =~ s/\s*\((.|~[\s\n\r]*)*?\)//;
  } else {
    $prayer =~ tr/()//d;
  }
  return $prayer;
}

#*** papal_antiphon_dum_esset($lang)
#	Returns the Magnificat antiphon "Dum esset" from the Common of
#	Supreme Pontiffs, where $lang is the language.
sub papal_antiphon_dum_esset($) {
  my $lang = shift;
  our $version;
  my %papalcommon = %{setupstring($lang, subdirname('Commune', $version) . "C4.txt")};
  return $papalcommon{'Ant 3 summi Pontificis'};
}

#*** sub gettempora($caller)
# return $name of tempora
# depending on caller
sub gettempora {
  our ($version, @dayname, $dayofweek, $day);
  my $caller = shift;
  my $tname =
      ($dayname[0] =~ /^Adv[34]$/ && $caller eq 'Invitatorium') ? 'Adv3'
    : ($dayname[0] =~ /^Adv/ && $caller ne 'Doxology' && $caller ne 'Nunc dimittis') ? 'Adv'
    : ($dayname[0] =~ /^Quad[56]/ && $caller ne 'Doxology') ? 'Quad5'
    : ($dayname[0] =~ /^Quad(?!p)/ && $caller ne 'Doxology') ? 'Quad'
    : ($dayname[0] =~ /^Pasc6/ || ($dayname[0] =~ /Pasc5/i && $dayofweek > 3 && $dayname[1] !~ /^Dominica/)) ? 'Asc'
    : ($dayname[0] =~ /^Pasc[0-5]/) ? 'Pasch'
    : ($dayname[0] =~ /^Pasc7/) ? 'Pent'
    : '';

  if ( ($caller eq 'Psalmi minor' || $caller eq 'Invitatorium' || $caller eq 'Hymnus matutinum')
    && ($tname eq 'Asc' || $tname eq 'Pent'))
  {
    $tname = 'Pasch';
  }

  if ($caller eq 'Lectio brevis Prima' && $version !~ /cist/i) {
    $tname ||= 'Per Annum';
  }

  if ($caller eq 'Hymnus major' && !$tname) {
    $tname = ($version !~ /cist|praedicatorum/i || ($hora eq 'Vespera' && $dayofweek == 6)) ? "Day$dayofweek" : 'Day0';
  }

  if ($caller =~ /^Capitulum|major$/ && !$tname) {    # caller is Capitulum major/minor or getfrompsalterium
    $tname =
      $dayofweek == 0
      || ($caller eq 'Capitulum minor' && $dayname[1] =~ /Duplex/i && $dayname[1] !~ /(Dominica|Vigilia)/i)
      ? 'Dominica'
      : 'Feria';
  }

  if ( $caller eq 'Doxology'
    || $caller eq 'Prima responsory'
    || ($version =~ /monastic|196|1955/i && $caller ne 'Psalmi minor' && $caller ne 'Nunc dimittis'))
  {
    if ($dayname[0] =~ /^Nat/) {
      $tname = ($day >= 6 && $day < 13) ? 'Epi' : 'Nat';
    } elsif ($dayname[0] =~ /^Epi[01]/i && $day < 14) {
      $tname = 'Epi';
    }
  }

  if (($caller eq 'MM Capitulum' || $caller eq 'Nunc dimittis') && $tname) {
    $tname = " $tname";

    if ($caller eq 'Nunc dimittis' && $dayname[0] =~ /^Quad[34]/) {
      $tname .= '3';
    }
  }

  $tname;
}
1;
