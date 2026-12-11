# Instructions for AI coding agents

Divinum Officium generates the Divine Office and the Mass under many rubrical
versions from plain-text data files in `web/www/` and Perl code in
`web/cgi-bin/`. The data files are not just text: they are also a small
programming language that the Perl code parses. Most damage from automated
changes has come from treating them as prose.

Read this file before changing anything. If the person you are working for asks
for something that conflicts with it, tell them before going ahead.

Further documentation:

- `web/www/horas/Help/technical.html`: the structure of the data files, the
  special characters, `[Rule]` items, conditionals, file naming and the table
  of ranks. Read the parts relevant to your change.
- `web/www/horas/Help/credits.html`: the printed books and other sources each
  version and language follows. Corrections must agree with these sources.
- `docs/how-the-calendar-works.md`: how the calendar is computed.

## How the data is organized

- `web/www/horas/<language>/` holds the Office for each language, in folders
  `Psalterium`, `Tempora`, `Sancti`, `Commune` and others. Folders whose names
  end in `M` (`SanctiM`, `TemporaM`, ...) hold Monastic variants; where a file
  is missing there, the one without `M` is used. Where a file is missing in a
  modern language, the English one is used (a hyphenated folder such as
  `Polski-Newer` falls back first to `Polski`). So adding, deleting or renaming
  a file can change what other versions and languages show.
- `web/www/missa/` holds the Mass in the same way.
- `web/www/horas/Ordinarium/` holds the skeleton of each Hour.
- `web/www/Tabulae/` holds the calendars (`Kalendaria`) and the tables of
  transfers (`Transfer`, `Stransfer`, `Tempora`).
- A Sancti file may have variants for particular rubrics, e.g. `12-08.txt` and
  `12-08o.txt` (see "Sancti" in `technical.html` for the suffixes). A fix to
  one may be needed in the others.
- Files are UTF-8 with precomposed accented letters (Unicode NFC). Most use
  LF line endings but some use CRLF: keep each file's line endings.

## Directives: never respell these

A file such as `web/www/horas/Latin/Sancti/12-08.txt` has sections headed
`[Name]`. Some hold liturgical text; others hold instructions to the program,
and even liturgical sections contain directives. The code matches all of the
following literally, so do not change their spelling, accents, punctuation or
capitalization unless the code or the text they refer to changes with them:

- Section names, including any condition after them:
  `[Responsory Vespera 1] (rubrica cisterciensis)`. Section names are the same
  in every language and are never translated.
- The `[Rank]` and `[Rule]` sections. Rank lines
  (`;;Duplex I classis;;6.5;;ex C11`) are parsed for the class, the numeric
  rank and the Common, and ranks are read only from the Latin files; in other
  languages everything after the first `;;` is ignored. Each `[Rule]` item
  needs its exact spelling (only capitalization is ignored). One added accent
  in a rank line changes how the Office is said.
- The names of Offices in `[Officium]` and in rank lines. The code matches
  words in them: for example, the liturgical colour comes from words such as
  *Beatæ Mariæ* or *Martyr* (`liturgical_color` in
  `web/cgi-bin/DivinumOfficium/Main.pm`), and
  `web/cgi-bin/horas/kalendar/ordo.pl` looks for *Feria* and *Infra Octav*.
- Conditionals in parentheses, such as `(sed rubrica 196)`,
  `(rubrica cisterciensis)`, `(deinde dicitur)` or
  `(atque rubrica altovadensis omittuntur)`. Their keywords (`si`, `deinde`,
  `vero`, `sed`, `atque`, `attamen`, `aut`, `et`, `nisi`, `loco hujus versus`,
  `dicitur`, `omittitur`, ...) are described under "Conditionals" in
  `technical.html`.
- References beginning with `@`, such as `@:Ant Vespera:s/;;.*//g` or
  `@Commune/C11:Lectio1`. The file and section names must not change. A
  regular expression in a reference must match the text it is applied to: if
  you correct that text (e.g. add a missing accent), change the expression to
  match, and check that the reference still gives the intended result.
- Lines beginning with `$` (a prayer from `Psalterium/Common/Prayers.txt`),
  `&` (a Perl subroutine) or `#` (a heading in `Ordinarium` files): the name
  after the sign is looked up.
- The words that start lines and are printed in red: `R.br`, `R.`, `V.`, `*`,
  `Ant.`, `Benedictio`, and the markers `v.`, `r.`, `!`, `_` and a final `~`.
- Numbers and references after `;;`, e.g. the psalm number in
  `Tota pulchra * es, María ... ;;109`.
- Lines in the `Tabulae` files.
- Gregorian chant (GABC) in braces, in the `Latin-gabc` files, which must
  match exactly.
- Any other word that also appears in `web/cgi-bin/`. Before changing a word
  that might be a keyword, search the code for it.

A section reached through `@` is shared: a change to it can appear in many
Offices on many days. Before editing a section, search for references to the
file and section.

## Liturgical text

- Follow the printed books listed in `credits.html` as closely as possible.
  In the pull request, say what you checked each correction against (e.g. a
  scan of a particular edition, or another digital text), and say so if you
  could not check it against a printed book at all.
- The Latin text follows the spelling of the 1962 books (e.g. *natalicio*,
  *abicere*) but keeps consonantal *j*. Differences between versions are made
  by the code, not the data: `spell_var` in `web/cgi-bin/horas/horascommon.pl`
  turns *j* into *i* for the 1960 rubrics, *cotidie* into *quotidie* and
  *Genetrix* into *Genitrix* for earlier ones, and makes several Cistercian
  adjustments. Do not "normalize" such spellings in the data, and write
  consonantal *j* in any new Latin text.
- The Cistercian books differ from the Roman ones in ways that must be kept
  (e.g. *quotidie*, consonantal *j*, no accented æ, œ or ý). Changes
  affecting Cistercian files should be reviewed by a Cistercian contributor.
- Accent only liturgical text. Rubrics, and references such as the book and
  chapter names before Matins lessons, are not accented.
- Capital letters are not accented.
- Do not add words to rubrics or to liturgical text that the source does not
  have.
- Not every apparent typo is one. A full stop after a Roman numeral followed by
  a comma (`IX.,`) is correct in some versions and not in others.
- The rules for orthography are still being settled; see discussion #5955.
  Do not make changes about which it is still undecided (e.g. accents on æ and
  œ) without asking there first.

## Testing

`prove -r -I web/cgi-bin/ t` runs the unit tests; continuous integration does
not, so run them yourself. `t/data-directives.t` checks the data for accents
in directives and similar damage. The tests cover very little of the output,
though: a pull request that broke hundreds of Offices would have passed all
of them except that one. They are necessary but not sufficient.

For any change to data or code, compare the Office generated before and after
the change with `admin/office-compare.sh`. It generates every Hour of each day
from the base commit and from your working tree (uncommitted changes
included), compares the text and writes a report:

```sh
admin/office-compare.sh -b upstream/master -- --from=12-01-2026 --to=12-31-2026
```

Use `-b` to name the commit to compare against, normally the upstream
`master` your branch started from. Options after `--` choose what to
generate (see `perl admin/office-snapshot.pl --help`): `--version` (default:
every version), `--year`, `--from`/`--to` or `--date` (default: the current
year), `--lang2` (default: English), `--dioecesis` (a local calendar, e.g.
`Urbis`; default: the general calendar) and `--mass`. The scripts need a
Perl with the modules in `cpanfile`; set `PERL` to choose one.

How much to test depends on the change:

- A correction to one Office: every version, for the days on which that
  Office or any section borrowed from it is said, including octaves, transfers
  and commemorations. If in doubt, take the whole month or season.
- Code changes, and data changes to many files or to shared files
  (`Psalterium`, `Commune`, `Ordinarium`, `Tabulae`, sections reached through
  `@`): every version for at least one full year.
- Changes to the calendar, transfers or anything that depends on the date of
  Easter: several years with different Easter dates, e.g.
  `--year=2008 --year=2026 --year=2038` (Easter on 23 March, 5 April and
  25 April; 2008 is also a leap year).
- Changes to a translation: add `--lang2=<language>`. Changes to the Mass:
  add `--mass`. Changes to files used only by a local calendar (e.g. in
  `Sancti/aliquibus locis` or `Sancti/Urbis`): add `--dioecesis=<name>`.

A full year of every version takes about 10 minutes on a 12-core machine
(about 20 with some languages other than English) and needs about 4 GB of
temporary disk space.

Read the whole report. It groups identical changes and lists, for each, the
pages affected and where (Hour, section and column), with substantive changes
first, then changes only in accents, case, punctuation, spacing or the
Unicode encoding of the same characters (marked "cosmetic"), and new Perl
warnings before both.

- Every change must be one you intended. A change on pages or in versions you
  did not mean to touch is a bug, even if the new text looks plausible.
- New warnings are bugs.
- If the report is long, check that each group corresponds to an intended
  edit; do not sample.

Then explain the report to the person you are working for: each kind of
change, why it happened, and which version and date show it. Ask them to
look at those Offices in a browser (`docker-compose up` serves the site on
http://localhost:8080/) and to read the diff. Do not open a pull request
until they have done so.

## Pull requests

- Maintainers prefer at most about one pull request a day from each
  contributor, since every merge starts a lengthy build. Combine related small
  fixes in one pull request, but keep different kinds of change (e.g. a code
  fix and a spelling pass) apart.
- Keep each pull request small enough that a person can read the whole diff.
  Reviewers will not check hundreds of files.
- Do not make passes over the whole corpus (accents, punctuation, spelling)
  without first agreeing on the rules in an issue or discussion. Then do them
  in small batches, e.g. one folder or month at a time, and list in the
  description which kinds of line were excluded.
- Do not resubmit a change that was reverted without discussing it first.
- Perl files must pass `perltidy` with the repository's `.perltidyrc` (run
  `perltidy FILE`); this is checked on every pull request.
- Fill in the pull request template (`.github/pull_request_template.md`). In
  the description, say:
  - what was changed and why, and for text corrections what you checked
    them against;
  - that an AI agent prepared the change;
  - how it was tested: the `office-compare.sh` command (versions, dates,
    languages), the summary line of its report, and what changed;
  - what the person you are working for checked by hand.
