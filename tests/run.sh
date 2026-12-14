#!/bin/sh
# Plain POSIX test runner: sh tests/run.sh
# shellcheck disable=SC2016  # backticks in single quotes are the test input
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
check="$root/scripts/no-stray-mentions.sh"
range="$root/scripts/check-range.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

passed=0
failed=0

ok() {
	passed=$((passed + 1))
}

bad() {
	failed=$((failed + 1))
	echo "FAIL: $1"
	[ -z "${2-}" ] || echo "$2" | sed 's/^/      /'
}

# run_msg FLAGS... -- MESSAGE ; sets rc and out
run_msg() {
	flags=""
	while [ "$1" != "--" ]; do
		flags="$flags $1"
		shift
	done
	shift
	printf '%s\n' "$1" >"$work/msg"
	# shellcheck disable=SC2086
	out=$("$check" $flags "$work/msg" 2>&1)
	rc=$?
}

pass() {
	name=$1
	msg=$2
	run_msg -- "$msg"
	if [ "$rc" -eq 0 ]; then ok; else bad "$name (expected pass, rc=$rc)" "$out"; fi
}

fail() {
	name=$1
	msg=$2
	login=${3-}
	run_msg -- "$msg"
	if [ "$rc" -ne 1 ]; then
		bad "$name (expected rc=1, got $rc)" "$out"
	elif [ -n "$login" ] && ! printf '%s' "$out" | grep -q "@$login "; then
		bad "$name (output does not name @$login)" "$out"
	else
		ok
	fi
}

nl='
'

# --- titles that must fail
fail "name with id" 'feat: write as another character with /ai @Name#id' Name
fail "plain mention" 'feat: thanks @alice' alice
fail "trailing dot" 'fix: ask @user.' user
fail "mention at start" '@alice fix the thing' alice
fail "mention after paren" 'fix: thing (@alice)' alice
fail "bot mention" 'deps: bump foo, thanks @dependabot' dependabot
fail "double at" 'fix: @@alice' alice
fail "unclosed backtick" 'fix: use `@alice here' alice
fail "mismatched backtick runs" 'fix: use ``@alice` here' alice
fail "mention after span" 'fix: `x`@alice' alice
fail "non-ascii letter before at" "fix: caf$(printf '\303\251')@alice" alice
fail "login with hyphen" 'fix: @some-user did it' some-user
fail "underscore after login" 'fix: @foo_bar' foo
fail "title not first line is blank-skipped" "${nl}${nl}fix: @alice" alice

# --- titles that must pass
pass "no mention" 'fix: plain title'
pass "backticked mention" 'fix: use `@alice` in config'
pass "double backtick span" 'fix: use ``@alice`` here'
pass "backtick span with inner backtick" 'fix: use ``a ` @alice`` here'
pass "scoped npm name types" 'deps: bump @types/node from 22 to 24'
pass "scoped npm name biome" 'deps: bump @biomejs/biome from 1 to 2'
pass "email" 'fix: contact name@example.com'
pass "at in word" 'fix: a@b'
pass "lone at" 'fix: use @ sign'
pass "at then punctuation" 'fix: handle @ and @! tokens'
pass "body is not scanned" "fix: title${nl}${nl}Body mentions @alice and @bob."
pass "signed-off trailer" "fix: title${nl}${nl}Signed-off-by: A B <a@example.com>"
pass "dependabot body" "deps: bump x${nl}${nl}Bumps x. Maintainer @dependabot rebase will rebase."

# --- BREAKING CHANGE footers
fail "breaking change footer" "feat!: new api${nl}${nl}BREAKING CHANGE: ask @alice to migrate" alice
fail "breaking-change hyphen footer" "feat!: new api${nl}${nl}BREAKING-CHANGE: ask @alice" alice
fail "breaking change lowercase" "feat: x${nl}${nl}breaking change: ask @alice" alice
fail "breaking change continuation line" "feat!: x${nl}${nl}BREAKING CHANGE: first line${nl}  continued with @alice" alice
fail "breaking change without colon" "feat!: x${nl}${nl}BREAKING CHANGE ask @alice" alice
pass "breaking change backticked" "feat!: x${nl}${nl}BREAKING CHANGE: ask \`@alice\`"
pass "breaking change clean" "feat!: x${nl}${nl}BREAKING CHANGE: drop v1"
pass "mention before footer is body" "feat!: x${nl}${nl}Thanks @alice${nl}${nl}BREAKING CHANGE: drop v1"
pass "prose after the breaking change note" "feat!: x${nl}${nl}BREAKING CHANGE: drop v1${nl}${nl}Thanks @alice"
fail "breaking change marker mid line" "feat!: x${nl}${nl}see BREAKING-CHANGE: ask @alice" alice
fail "breaking change note then bullets" "feat!: x${nl}${nl}BREAKING CHANGE: drop v1${nl}- ask @alice" alice

# --- nested commits and split commits
fail "nested commit block" "chore: x${nl}${nl}BEGIN_NESTED_COMMIT${nl}fix: nested @alice${nl}END_NESTED_COMMIT" alice
fail "nested marker mid line" "chore: x${nl}${nl}note BEGIN_NESTED_COMMIT fix: n @alice" alice
fail "split commit with scope containing paren" "chore: x${nl}${nl}fix(a(b)): y @alice" alice
fail "split commit after prose" "chore: x${nl}${nl}prose${nl}${nl}perf: y @alice${nl}${nl}trailing prose" alice
pass "split type not in release-please list is body" "chore: x${nl}${nl}wip: y @alice${nl}${nl}trailing prose"
pass "two blank lines before prose" "chore: x${nl}${nl}${nl}prose @alice"

# --- footer lines: release-please makes each one a changelog entry
fail "footer fix entry" "fix: a${nl}${nl}fix: b @bob" bob
fail "footer after text paragraph" "fix: a${nl}${nl}Some text${nl}${nl}fix: b @bob${nl}${nl}More text" bob
fail "footer after signoff" "fix: a${nl}${nl}Signed-off-by: x${nl}fix: b @bob" bob
fail "footer right after title" "fix: a${nl}fix: b @bob" bob
fail "footer scoped feat" "fix: a${nl}${nl}feat(scope): c @bob" bob
fail "footer under hidden type" "chore: a${nl}${nl}fix: b @bob" bob
fail "footer in second footer paragraph" "fix: a${nl}${nl}fix: b${nl}${nl}fix: c @carol" carol
fail "footer deps" "chore: a${nl}${nl}deps: bump to @dave" dave
fail "footer bang" "fix: a${nl}${nl}fix!: b @bob" bob
fail "footer uppercase type" "fix: a${nl}${nl}FIX: b @bob" bob
fail "footer unknown token" "fix: a${nl}${nl}Reviewed-by: @bob" bob
fail "footer after merge body title" "Merge pull request #7 from o/b${nl}${nl}fix: t${nl}${nl}fix: extra @bob" bob
fail "footer hash form" "fix: a${nl}${nl}Refs #12 @bob" bob
pass "footer line mid paragraph is prose" "fix: a${nl}${nl}line one${nl}fix: b @bob${nl}line three"
pass "footer line indented is prose" "fix: a${nl}${nl}  fix: b @bob"
pass "footer without mention" "fix: a${nl}${nl}Closes #12${nl}Signed-off-by: A <a@example.com>"
pass "footer scoped package" "fix: a${nl}${nl}deps: bump @types/node"
pass "footer allowed" "fix: a${nl}${nl}fix: b @bob${nl}Allow-mention: bob"
fail "footer after allow line still scanned" "fix: a${nl}${nl}Allow-mention: alice${nl}fix: b @bob" bob

# --- merge commits
fail "merge title body mention" "Merge pull request #7 from owner/branch${nl}${nl}fix: thanks @alice" alice
pass "merge title clean" "Merge pull request #7 from owner/branch${nl}${nl}fix: thanks"
pass "merge branch" "Merge branch 'main' into feature"

# --- Allow-mention
pass "allow right login" "fix: thanks @alice${nl}${nl}Allow-mention: alice"
pass "allow is case-insensitive" "fix: thanks @Alice${nl}${nl}allow-MENTION: ALICE"
fail "allow wrong login" "fix: thanks @alice${nl}${nl}Allow-mention: bob" alice
fail "allow covers one of two" "fix: @alice and @bob${nl}${nl}Allow-mention: alice" bob
pass "allow two logins" "fix: @alice and @bob${nl}${nl}Allow-mention: alice${nl}Allow-mention: bob"
fail "allow with at sign is not a login" "fix: thanks @alice${nl}${nl}Allow-mention: @alice" alice
fail "allow in title is no trailer" "Allow-mention: alice @alice" alice
pass "allow after breaking change footer" "feat!: x${nl}${nl}BREAKING CHANGE: ping @alice${nl}Allow-mention: alice"

printf '%s\n' "fix: thanks @alice" "" "Allow-mention: alice" >"$work/a"
printf '%s\n' "fix: also thanks @alice" >"$work/b"
if "$check" "$work/a" >/dev/null 2>&1; then ok; else bad "allow in same commit"; fi
if "$check" "$work/b" >/dev/null 2>&1; then
	bad "allow must not carry to another commit"
else ok; fi

# --- git template stripping
template="feat!: clean title

BREAKING CHANGE: drop v1

# Please enter the commit message for your changes. Lines starting
# with '#' will be ignored, and an empty message aborts the commit.
#
# On branch @alice
# Changes to be committed:
#	modified:   @alice/file.txt
# ------------------------ >8 ------------------------
diff --git a/x b/x
+ thanks @bob"
run_msg --strip-git-template -- "$template"
if [ "$rc" -eq 0 ]; then ok; else bad "template stripped with flag" "$out"; fi
template_footer="chore: clean title

deps: bump @bob

# Please enter the commit message for your changes. Lines starting
# with '#' will be ignored, and an empty message aborts the commit.
#
# On branch main"
run_msg --strip-git-template -- "$template_footer"
if [ "$rc" -eq 1 ]; then ok; else bad "footer found above the template (rc=$rc)" "$out"; fi
run_msg --strip-git-template -- "#12 fix @alice"
if [ "$rc" -eq 1 ]; then ok; else bad "hash title still scanned with flag (rc=$rc)"; fi
run_msg --strip-git-template -- "fix: x${nl}${nl}BREAKING CHANGE: ping @alice${nl}${nl}# Please enter the commit message"
if [ "$rc" -eq 1 ]; then ok; else bad "footer before template still scanned (rc=$rc)"; fi

# --- CRLF
run_msg -- "fix: x @alice$(printf '\r')"
if [ "$rc" -eq 1 ]; then ok; else bad "crlf title (rc=$rc)"; fi

# --- usage errors
"$check" "$work/does-not-exist" >/dev/null 2>&1
if [ $? -eq 2 ]; then ok; else bad "missing file must exit 2"; fi
"$check" >/dev/null 2>&1
if [ $? -eq 2 ]; then ok; else bad "no arguments must exit 2"; fi
"$check" --bogus "$work/a" >/dev/null 2>&1
if [ $? -eq 2 ]; then ok; else bad "unknown flag must exit 2"; fi
"$check" "$work" >/dev/null 2>&1
if [ $? -eq 2 ]; then ok; else bad "directory must exit 2"; fi

# --- label shows in output
run_msg --label commit-abc123 -- "fix: @alice"
if printf '%s' "$out" | grep -q "commit-abc123"; then ok; else bad "label in output" "$out"; fi

# --- range script
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

repo="$work/repo"
git init -q -b main "$repo"
git -C "$repo" commit -q --allow-empty -m "chore: root"
base=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" commit -q --allow-empty -m "feat: clean one"
git -C "$repo" commit -q --allow-empty -m "fix: depends on @types/node"
clean_head=$(git -C "$repo" rev-parse HEAD)

cd "$repo" || exit 1

out=$("$range" "$base" "$clean_head" 2>&1)
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "2 commits"; then ok; else bad "range clean (rc=$rc)" "$out"; fi

out=$("$range" "$base" "$clean_head" "feat: thanks @alice" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q "pull request title"; then ok; else bad "range PR title fails (rc=$rc)" "$out"; fi

out=$("$range" "$base" "$clean_head" "feat: fine title" 2>&1)
rc=$?
if [ "$rc" -eq 0 ]; then ok; else bad "range PR title clean" "$out"; fi

git commit -q --allow-empty -m "fix: write as @Name#id"
git commit -q --allow-empty -m "fix: allowed @bob" -m "Allow-mention: bob"
git commit -q --allow-empty -m "fix: unrelated clean"
bad_head=$(git rev-parse HEAD)
out=$("$range" "$base" "$bad_head" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q "@Name " && ! printf '%s' "$out" | grep -q "@bob "; then
	ok
else bad "range reports only the stray commit (rc=$rc)" "$out"; fi

git checkout -q -b side "$base"
git commit -q --allow-empty -m "fix: side work"
git checkout -q main
git merge -q --no-ff side -m "Merge branch 'side' with thanks to @carol"
merge_head=$(git rev-parse HEAD)
out=$("$range" "$bad_head" "$merge_head" 2>&1)
rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q "@carol "; then ok; else bad "range scans merge commits (rc=$rc)" "$out"; fi

out=$("$range" "$base" "$base" 2>&1)
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "0 commits"; then ok; else bad "range empty" "$out"; fi

out=$("$range" "0000000000000000000000000000000000000000" "$merge_head" 2>&1)
if [ $? -eq 2 ]; then ok; else bad "range unknown base must exit 2" "$out"; fi

"$range" >/dev/null 2>&1
if [ $? -eq 2 ]; then ok; else bad "range without args must exit 2"; fi

echo "passed: $passed, failed: $failed"
[ "$failed" -eq 0 ]
