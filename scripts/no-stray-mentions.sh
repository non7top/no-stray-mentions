#!/bin/sh
# Fail when a commit message holds an @login mention that GitHub would turn
# into a link and list as a release contributor. See README.md for the rule.
#
# usage: no-stray-mentions.sh [--strip-git-template] [--label TEXT] MESSAGE_FILE
# exit:  0 clean, 1 stray mention found, 2 usage or read error

set -eu

usage() {
	echo "usage: no-stray-mentions.sh [--strip-git-template] [--label TEXT] MESSAGE_FILE" >&2
	exit 2
}

strip_template=0
label=""
while [ $# -gt 0 ]; do
	case $1 in
	--strip-git-template) strip_template=1 ;;
	--label)
		[ $# -ge 2 ] || usage
		label=$2
		shift
		;;
	--) shift; break ;;
	-*) usage ;;
	*) break ;;
	esac
	shift
done
[ $# -eq 1 ] || usage
file=$1
if [ ! -f "$file" ] || [ ! -r "$file" ]; then
	echo "no-stray-mentions: cannot read message file: $file" >&2
	exit 2
fi
[ -n "$label" ] || label=$file

rc=0
NSM_LABEL=$label LC_ALL=C awk -v strip="$strip_template" '
# Replace every backtick code span with a space. A run of N backticks closes
# at the next run of exactly N; an unclosed run stays literal text.
function strip_spans(s,    out, i, n, run, j, k, m, p, found) {
	out = ""
	n = length(s)
	i = 1
	while (i <= n) {
		if (substr(s, i, 1) != "`") {
			out = out substr(s, i, 1)
			i++
			continue
		}
		run = 0
		j = i
		while (j <= n && substr(s, j, 1) == "`") {
			run++
			j++
		}
		k = j
		found = 0
		while (k <= n) {
			if (substr(s, k, 1) == "`") {
				m = 0
				p = k
				while (p <= n && substr(s, p, 1) == "`") {
					m++
					p++
				}
				if (m == run) {
					found = 1
					break
				}
				k = p
			} else {
				k++
			}
		}
		if (found) {
			out = out " "
			i = p
		} else {
			out = out substr(s, i, run)
			i = j
		}
	}
	return out
}

function scan(s, where,    t, n, i, j, key) {
	t = strip_spans(s)
	n = length(t)
	for (i = 1; i <= n; i++) {
		if (substr(t, i, 1) != "@")
			continue
		if (i > 1 && substr(t, i - 1, 1) ~ /[A-Za-z0-9_]/)
			continue
		j = i + 1
		while (j <= n && substr(t, j, 1) ~ /[A-Za-z0-9-]/)
			j++
		if (j == i + 1)
			continue
		if (substr(t, j, 1) == "/")
			continue
		key = substr(t, i + 1, j - i - 1) SUBSEP s
		if (key in seen_hit)
			continue
		seen_hit[key] = 1
		nh++
		hit_login[nh] = substr(t, i + 1, j - i - 1)
		hit_where[nh] = where
		hit_line[nh] = s
	}
}

# Scan message line i once, whichever rule reaches it first.
function scanline(i, where) {
	if (i in done)
		return
	done[i] = 1
	scan(L[i], where)
}

# <token> <separator> as the conventional-commits parser reads a footer start.
function footer_start(s) {
	if (s ~ /^BREAKING[ -]CHANGE(:| #)/)
		return 1
	return (s ~ /^[^ \t():!]+(\([^()]+\))?!?(:| #)/)
}

# True when lines k..e are footers only: footer lines, indented continuations, blank lines.
function all_footers(k, e,    i) {
	i = k
	while (i <= e) {
		if (L[i] == "") {
			i++
			continue
		}
		if (!footer_start(L[i]))
			return 0
		i++
		while (i <= e && (L[i] == "" || L[i] ~ /^[ \t]/))
			i++
	}
	return 1
}

function analyze(    i, j, k, p, s, e, np, v, low, ps) {
	scanline(t, "title")

	for (i = t + 1; i <= n; i++) {
		low = tolower(L[i])
		if (low ~ /^[ \t]*allow-mention:[ \t]*[a-z0-9-]+[ \t]*$/) {
			v = low
			sub(/^[ \t]*allow-mention:[ \t]*/, "", v)
			sub(/[ \t]*$/, "", v)
			allow[v] = 1
		}
	}

	if (L[t] ~ /^Merge pull request #[0-9]+ from /) {
		for (j = t + 1; j <= n; j++)
			if (L[j] !~ /^[ \t]*$/)
				break
		if (j <= n)
			scanline(j, "title (merge commit body)")
	}

	# release-please splits a message into separate commits at a blank line
	# followed by a conventional type.
	np = 1
	ps[1] = t
	for (i = t + 1; i <= n; i++)
		if (L[i - 1] == "" && L[i] ~ /^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.*\))?: /) {
			np++
			ps[np] = i
		}

	for (p = 1; p <= np; p++) {
		s = ps[p]
		e = (p < np) ? ps[p + 1] - 1 : n
		if (p > 1)
			scanline(s, "commit entry")
		# the footer section is the longest run of footers that reaches the end of the part
		for (k = s + 1; k <= e; k++) {
			if (L[k] == "")
				continue
			if (all_footers(k, e)) {
				for (j = k; j <= e; j++)
					scanline(j, "footer")
				break
			}
		}
	}

	# a BREAKING CHANGE note runs to the next blank line
	for (i = t + 1; i <= n; i++) {
		low = tolower(L[i])
		if (low ~ /^[ \t|*]*breaking[ -]change([: \t]|$)/ || index(L[i], "BREAKING-CHANGE:") > 0)
			for (j = i; j <= n && L[j] !~ /^[ \t]*$/; j++)
				scanline(j, "BREAKING CHANGE note")
	}

}

# release-please parses text between BEGIN_NESTED_COMMIT and END_NESTED_COMMIT
# as separate commits and the rest as the main message. Scan nested text in
# full and keep only the main message in L[1..n].
function split_nested(    i, q, np, idx, main, msg, nested, nn, r, P, NL, M) {
	msg = L[1]
	for (i = 2; i <= n; i++)
		msg = msg "\n" L[i]
	np = split(msg, P, "BEGIN_NESTED_COMMIT")
	if (np < 2)
		return
	main = P[1]
	for (q = 2; q <= np; q++) {
		idx = index(P[q], "END_NESTED_COMMIT")
		if (idx > 0) {
			nested = substr(P[q], 1, idx - 1)
			main = main substr(P[q], idx + 17)
		} else {
			nested = P[q]
		}
		nn = split(nested, NL, "\n")
		for (r = 1; r <= nn; r++)
			scan(NL[r], "nested commit")
	}
	for (i = 1; i <= n; i++)
		delete L[i]
	n = split(main, M, "\n")
	for (i = 1; i <= n; i++)
		L[i] = M[i]
}

BEGIN { nh = 0; n = 0; stop = 0; label = ENVIRON["NSM_LABEL"] }

{
	line = $0
	sub(/\r$/, "", line)
	if (strip == 1 && (line ~ /^# -+ >8 -+$/ || line ~ /^# Please enter /))
		stop = 1
	if (stop)
		next
	n++
	L[n] = line
}

END {
	t = 0
	for (i = 1; i <= n; i++)
		if (L[i] !~ /^[ \t]*$/) {
			t = i
			break
		}
	if (t) {
		scan(L[t], "title")
		split_nested()
		t = 0
		for (i = 1; i <= n; i++)
			if (L[i] !~ /^[ \t]*$/) {
				t = i
				break
			}
		if (t)
			analyze()
	}

	bad = 0
	for (h = 1; h <= nh; h++) {
		if (tolower(hit_login[h]) in allow)
			continue
		bad = 1
		printf "no-stray-mentions: %s: @%s in %s: %s\n", label, hit_login[h], hit_where[h], hit_line[h]
		hint[tolower(hit_login[h])] = hit_login[h]
	}
	if (bad) {
		print "GitHub lists every @mention in release notes as a contributor."
		print "Put the text in backticks. If a commit mention is intended, add a trailer line to that commit (a pull request title has no trailers):"
		for (l in hint)
			print "  Allow-mention: " hint[l]
		exit 1
	}
	exit 0
}
' "$file" >&2 || rc=$?

if [ "$rc" -ge 2 ]; then
	echo "no-stray-mentions: internal error (awk exit $rc)" >&2
	exit 2
fi
exit "$rc"
