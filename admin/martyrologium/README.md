# Martyrologium

Each elogium is stored once, under a key. The Latin file for a day lists
which entries the day has and in what order; every language uses the same
keys, so the columns line up entry for entry and a version rule like
"1960 drops this one" is written once instead of once per language.

An entry a language has not translated is filled from the reader's
fallback language. If nobody in that chain has it, it is left out rather
than shown in Latin. An entry the Latin has no text for only shows in
the language that has it.

**If you are adding or fixing a translation, you only ever supply words.**
Order, and which versions have what, come from the Latin.

## Adding a translation

Write plain files the way the martyrology has always been written — a
heading line, `_`, then one elogium per line — name them `MM-DD.txt`, and:

```
perl import_translation.pl --lang Deutsch --src ~/deutsch
perl verify.pl
```

Any subset of the year is fine; import a month, look at it, come back to
the rest. The day files can be Word documents too (`MM-DD.docx`), and a
folder can mix the two.

If what you have is the book as it is printed, a day to a page, hand it
in whole: one file for a month, a run of months, or the year, in Word
or in plain text with a form feed between pages.

```
perl import_translation.pl --lang Francais --src Janvier.docx --month 1 --replace
perl import_translation.pl --lang Francais --src Mars-Avril-Mai.docx --month 3-5 --replace
perl import_translation.pl --lang Deutsch --src jahr.txt
```

Each page is the next day, so the file must have exactly as many pages
as its months have days (February has 29: the last is the leap day),
and a year 366. A page opens on its heading, then a blank line or a
`_`, then one elogium per paragraph. `--month` can be left out when the
file is one month and its name starts with it (`01.docx`). If what you
have is twelve monthly files in the old style, without page breaks
(`01.txt` .. `12.txt`), run `split_months.pl` in that folder first to
cut them into days.

The import keeps a copy of your files under
`obsolete/martyrologium-source`, matches each line against the Latin, and
gives it that Latin key. Lines it cannot match keep a key of their own.
Only keys in the Latin index are printed, so such a line shows only if
you add its key to the Latin (an `@:Key` line in the index and an empty
`[Key]` section), or tag it: `[Key] (dioecesis Angliae)` for a local
calendar, `[Key] (rubrica Cisterciensis)` for a Cistercian entry.
To redo a language already in the tree, point `--src` at its files under
`obsolete/martyrologium-source` and pass `--replace`.

Run `verify.pl` after any change. It exits non-zero if something no longer
renders that should.

## The files

One folder per language, one file per day:

```
web/www/horas/<Lang>/Martyrologium/MM-DD.txt

[Titulus]           the day's heading
[Separatio]         only when the separator is not a plain '_'
[Martyrologium]     the day in order — Latin only
[Nazianzi]          one section per elogium
[Hermae]
```

A translation carries only `[Titulus]` and its entries. It inherits the
Latin's index, which is what keeps the columns together.

Values are the lines verbatim. A leading `=` escapes a line that would
otherwise read as section grammar (`=_` is a literal `_`, `=` alone is a
blank line, and a line opening with `(` needs it too).

## Syntax at a glance

In any language file:

```
[Key]                     the entry's text, in every version
[Key] (rubrica 196)       this text instead, in versions whose name has 196:
                          all those under the 1960 rubrics (Rubrics 1960,
                          Monastic 1963, Ordo Praedicatorum 1962)
                          ("aut" is "or": rubrica 1888 aut rubrica 1906)
[Key] (rubrica 1906)      left empty: those versions print nothing here
[Key]                     left empty next to an older version's text: later
                          versions show the older text until it is translated
@:Key                     in [Titulus]: announce that entry in the heading
@:Other                   as an entry's text: said already inside [Other],
                          so print nothing here
@:Titulus                 as an entry's text: said already in the heading
@Martyrologium/MM-DD:Key  as an entry's text: use the text from that day
[Key] (dioecesis Angliae) an entry of a local calendar, with no Latin key:
                          shown where this file puts it, for readers of
                          that diocese, or on the general calendar while
                          the settings don't offer that diocese
[Key] (rubrica Cisterciensis)
                          with no Latin key: a Cistercian entry, shown
                          where this file puts it in the Cistercian versions
```

In the Latin `[Martyrologium]` list only:

```
@:Key                     the day has this entry, in this place
(rubrica 196 omittitur)   on the line under it: but not in these versions
(rubrica 196 dicitur)     on the line above it: only in these versions
```

## The five things you can write

Everything below works in any language file, not only the Latin.

**1. An entry.** One section per elogium, named by its key.

```
[Bernardi]
At Clairvaux, holy Bernard, Abbot...
```

**2. A version's own wording.** Same key, a rubric after the bracket. The
plain section is the ordinary wording; the qualified one replaces it for
that version only.

```
[Bernardi] (rubrica Cisterciensis)
what the Cistercian book says instead
```

**3. A heading that announces the day's feast.** Some books announce the
feast above the rule and then say "upon the same day, were born into the
better life" below it, where the Latin prints the same elogium as the
first one under the rule. Don't copy the words into the heading — ask for
the entry by key:

```
[Titulus]
@:Joannis
Upon the same 6th day of May, were born into the better life:
```

The call is answered only while the Latin keeps that entry at the head of
the day. A version that drops the entry outright (example: 1960 dropped the
Octave of St Stephen on 2 January) simply has no feast to announce, and
the rest of the heading stands without it. But a version that keeps the
entry and moves it down — 1960 did that on 6 May, when the feast of St
John before the Latin Gate went — takes the heading with it: the entry
falls in among the elogia where the Latin now puts it, and "upon the same
day" has nothing left to be about.

Write the call only where the Latin agrees the entry comes first. Where
your book announces above the rule something the Latin keeps far down the
list, leave it alone: the Latin decides the order, here as everywhere.

An empty `[Titulus]` is not the same as no `[Titulus]`: a language
without one takes the fallback's, a language with a blank one shows a
blank. So if your book announces nothing and opens straight on the
elogia — as the Italian and the Polish do — write the blank one, or the
column will announce the day in English.

```
[Titulus]

```

**4. An entry your book says inside another one.** The books do not always
divide a day the same way. On 20 December the Latin has *Liberáti et
Bájuli* and then a notice of Ammon, Zeno and the rest; the French says all
of them in one line. That line takes one key, and without something in
the other the reader gets Bajulus twice — once in the list he is already
in, once from the fallback on his own.

So instead of a translation, write where it was already said:

```
[Liberati-Bajuli]
@:Alexandriae-Ammonis
```

That entry then prints nothing and nothing is filled in for it.

If your book *also* has the saint on another day, point at the Latin's
day instead of copying the text. The Latin needs an empty key for it on
that day. Example (Spanish 09-25):

```
[Vincentii-Strambi]
@Martyrologium/01-01:Vincentii-Strambi
```

If it was said in the day's heading, write `@:Titulus`.

**5. Nothing.** Leaving a key out is fine and normal — the column falls
back. Only write a note (4) when your book has already said it elsewhere.

To print nothing for an entry in some versions, leave that version's
section empty:

```
[Key] (rubrica 1888 aut rubrica 1906)

```

## Keys

Keys are always Latin, whichever book the entry came from: an entry only
the Czech has is `Alberici-Cisterciensis`, not `V-Citeaux`. A key is made
from the elogium's own words — the word introducing the name (`sancti`,
`beátæ`, `sanctórum`) and the next capitalised word or two.

Entries naming nobody are keyed by number and kind
(`Quadraginta-Trium-Monachorum`), or failing that by place.

**One saint, one key.** If you find the same saint under two keys on a
day, that is a bug: the two should be one, or one should be a note (4).

**Use the Latin's day.** If your book has a saint on a different day
from the Latin, put the text under the Latin's key on the Latin's day,
and don't keep a copy on your book's day. A different notice (a feast
kept that day, "mention is made upon the 24th") stays where it is.

**Cistercian-only entries.** They need nothing in the Latin. Tag the
section in your language and it shows in the Cistercian versions, where
your file puts it:

```
[Alberici-Cisterciensis] (rubrica Cisterciensis)
V Citeaux ve Francii svatý Alberich...
```

**Instructions are not entries.** "Kneel and say the Ave" and the like
go inside the entry they follow, on their own line, as a rubric:

```
Narození Nejblahoslavenější vždy Panny a Bohorodičky Marie. †
/:Stoupneme si a pomodlíme se skloněni potichu AVE MARIA.:/
```

## The older books

| Versions | Rubric | Book |
|---|---|---|
| Tridentine 1570, Monastic 1617 | `rubrica 1570 aut rubrica 1617` | 1584 martyrology (1585 and 1589 printings) |
| Tridentine 1888, Tridentine 1906 | `rubrica 1888 aut rubrica 1906` | 1902 Rome edition; Bute's English translates it |

To make an older version match its book, in the Latin:

- **Not in the book:** add `(rubrica 1570 aut rubrica 1617 omittitur)`
  under the index line.
- **Different wording:** add `[Key] (rubrica 1888 aut rubrica 1906)`
  with the book's words.
- **On a different day in the book:** omit it on the modern day, and on
  the book's day refer to it, putting any different wording under the
  modern key:

```
(rubrica 1570 aut rubrica 1617 aut rubrica 1888 aut rubrica 1906 dicitur)
@Martyrologium/01-17:Juliani
```

- **Only in the book:** give it its own key, said only under the rubric.

In a translation of an older book (such as Bute's English), put its
text under the same rubric, `[Key] (rubrica 1888 aut rubrica 1906)`.
Then:

- If that text is still right for the modern versions, also add an
  empty `[Key]`. Modern versions show the old text until someone
  translates the modern one.
- If it is wrong for them ("on the morrow", a feast on another day),
  leave the empty `[Key]` out. Modern versions then fall back.

An older version never shows text from a newer book.

The files in `obsolete/martyrologium-source/Latin/Martyrologium1570` are
a record of what 1570 shows, so `verify.pl` notices when it changes.

## Leap years

In a leap year, 24 February reads `02-29.txt` and 25-29 February read
the file of the day before, so Matthias falls on the 25th by himself.

For text that depends on the year, use `anno bissextili` (leap year) or
`anno communi` (other years):

```
@:Matthiae-2
(anno bissextili omittitur)
```

`verify.pl` checks such days in both kinds of year. To run the audit for
a leap year:

```
perl -e 'our $year = 2028; $0 = "admin/martyrologium/audit.pl"; do "./admin/martyrologium/audit.pl"'
```

## Names

Names are matched by folding the spellings that vary predictably between
Latin and its vernaculars — ae/e, ph/f, th/t, j/i, doubled letters,
dropped h, Latin case endings, and `-ti-`/`-ci-`/`-zi-` for the Romance
languages.

Names differing by history rather than spelling (Michaélis/Miguel,
Gállia/Francia) live in `namelex/<Lang>.txt`. The block above the marker
is yours: `stem stem` adds a pair, `-stem stem` drops a wrong one. Add a
pair there when the import keeps missing a saint you know is the same.

## Tools

```
split_months.pl         monthly files -> day files
import_translation.pl   day files, or a month or year a day to a page
                        (.txt or .docx) -> the language's Martyrologium folder
verify.pl               nothing renders differently than it should
namelex/                name lists, one per language
internal/selftest.pl    the rendering rules, on a made-up language
```
