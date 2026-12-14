#!/bin/sh
# Run no-stray-mentions.sh over every commit in BASE..HEAD, merge commits
# included, and optionally over a pull request title.
#
# usage: check-range.sh BASE HEAD [PR_TITLE]
# exit:  0 all clean, 1 stray mention found, 2 usage or git error

set -eu

if [ $# -lt 2 ] || [ $# -gt 3 ]; then
	echo "usage: check-range.sh BASE HEAD [PR_TITLE]" >&2
	exit 2
fi
base=$1
head=$2
title=${3-}

here=$(dirname "$0")
check="$here/no-stray-mentions.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

if ! git rev-list --reverse "$base..$head" >"$tmp/revs" 2>"$tmp/err"; then
	cat "$tmp/err" >&2
	echo "no-stray-mentions: cannot list $base..$head; fetch full history (actions/checkout with fetch-depth: 0)" >&2
	exit 2
fi

status=0
count=0

run_check() {
	rc=0
	"$check" "$@" || rc=$?
	case $rc in
	0) ;;
	1) status=1 ;;
	*) exit 2 ;;
	esac
}

if [ -n "$title" ]; then
	printf '%s\n' "$title" >"$tmp/title"
	run_check --label "pull request title" "$tmp/title"
fi

while read -r sha; do
	count=$((count + 1))
	if ! git log -1 --format=%B "$sha" >"$tmp/msg"; then
		echo "no-stray-mentions: cannot read commit $sha" >&2
		exit 2
	fi
	short=$(printf '%.12s' "$sha")
	run_check --label "commit $short" "$tmp/msg"
done <"$tmp/revs"

if [ "$status" -eq 0 ]; then
	echo "no-stray-mentions: ok ($count commits in $base..$head checked)"
fi
exit "$status"
