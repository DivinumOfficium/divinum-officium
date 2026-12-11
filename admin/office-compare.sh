#!/bin/sh
#
# office-compare.sh - show how your changes affect the generated Office.
#
# Generates the Office from a base commit (in a temporary git worktree) and
# from your working tree, including uncommitted changes, then compares the two
# with office-diff.pl. Run it from anywhere in the checkout.
#
# Examples:
#   admin/office-compare.sh                      # every version, this year
#   admin/office-compare.sh -- --from=12-01-2026 --to=12-31-2026
#   admin/office-compare.sh -b upstream/master -- --version='Rubrics 1960 - 1960' --year=2026 --year=2027
#   admin/office-compare.sh -i accents -- --lang2=Français --mass
#
# It needs a Perl with the modules listed in cpanfile installed
# (e.g. with: cpanm --installdeps .). Set PERL to use a Perl other than the
# first one on your PATH.

set -eu

usage() {
  cat <<'EOF'
Usage: admin/office-compare.sh [-b BASE] [-o DIR] [-i LIST] [-k] [-- SNAPSHOT-OPTIONS...]

Compare the Office generated from BASE with the Office generated from the
working tree, and write a report of the differences.

  -b BASE   commit to compare against [default: where HEAD branched from
            master, i.e. git merge-base HEAD master]
  -o DIR    folder for the snapshots and report [default: a new temporary
            folder]; must not exist or be empty
  -i LIST   differences to ignore, passed to office-diff.pl --ignore
            (accents, case, ij, punctuation, spacing)
  -k        keep the snapshots (they are deleted after the report is written
            if -o is not given)
  -h        this text

Options after -- go to office-snapshot.pl, e.g. --version, --year, --from,
--to, --date, --lang2, --mass, --jobs. Without date options the whole current
year is generated; without --version, every version of the Office.
See: perl admin/office-snapshot.pl --help

Exit status: 0 if nothing changed, 1 if something did, 2 on error.
EOF
}

base=
dir=
ignore=
keep=0

while getopts b:o:i:kh opt; do
  case $opt in
  b) base=$OPTARG ;;
  o) dir=$OPTARG ;;
  i) ignore=$OPTARG ;;
  k) keep=1 ;;
  h)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
  esac
done
shift $((OPTIND - 1))
[ "${1:-}" = -- ] && shift

perl=${PERL:-perl}

if ! "$perl" -MCGI -MAlgorithm::Diff -e 1 2>/dev/null; then
  echo "$perl lacks modules listed in cpanfile (e.g. CGI, Algorithm::Diff)." >&2
  echo "Install them (cpanm --installdeps .) or set PERL to a Perl that has them." >&2
  exit 2
fi
root=$(git rev-parse --show-toplevel) || exit 2
admin=$root/admin

if [ -z "$base" ]; then
  base=$(git -C "$root" merge-base HEAD master) || {
    echo "Cannot find where HEAD branched from master; use -b BASE" >&2
    exit 2
  }
fi
base_desc=$(git -C "$root" rev-parse --short "$base^{commit}") || exit 2

if [ -n "$dir" ]; then
  keep=1
  mkdir -p "$dir"
else
  dir=$(mktemp -d "${TMPDIR:-/tmp}/office-compare.XXXXXX")
fi
dir=$(cd "$dir" && pwd)
worktree=$dir/base-tree

cleanup() {
  if [ -d "$worktree" ]; then
    git -C "$root" worktree remove --force "$worktree" 2>/dev/null || true
  fi
  if [ "$keep" = 0 ]; then
    rm -rf "$dir/before" "$dir/after"
  fi
}
trap cleanup EXIT
trap 'exit 2' INT TERM

echo "Checking out $base ($base_desc) in $worktree" >&2
git -C "$root" worktree add --quiet --detach "$worktree" "$base"

echo "Generating BEFORE ($base_desc)" >&2
"$perl" "$admin/office-snapshot.pl" --root="$worktree" --out="$dir/before" "$@" || [ $? = 1 ]

echo "Generating AFTER (working tree)" >&2
"$perl" "$admin/office-snapshot.pl" --root="$root" --out="$dir/after" "$@" || [ $? = 1 ]

git -C "$root" worktree remove --force "$worktree"

status=0
"$perl" "$admin/office-diff.pl" ${ignore:+--ignore="$ignore"} \
  --report="$dir/report.txt" --failures="$dir/differing-pages.txt" \
  "$dir/before" "$dir/after" || status=$?

if [ "$keep" = 1 ]; then
  echo "Snapshots in $dir/before and $dir/after" >&2
fi
echo "Report: $dir/report.txt" >&2
exit $status
