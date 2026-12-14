#!/bin/sh
# Run the published hook definition (.pre-commit-hooks.yaml) through pre-commit
# at the commit-msg stage, from inside a git repository.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# try-repo clones committed state, so snapshot the working tree (committed or not) into a fresh repo.
mkdir "$work/hook"
cp -R "$root/." "$work/hook/"
rm -rf "$work/hook/.git"
git init -q "$work/hook"
git -C "$work/hook" add -A
git -C "$work/hook" commit -q -m "test snapshot" || exit 1

git init -q "$work/consumer"
cd "$work/consumer" || exit 1

status=0

run_hook() {
	pre-commit try-repo "$work/hook" no-stray-mentions \
		--hook-stage commit-msg --commit-msg-filename "$work/msg" >"$work/out" 2>&1
}

printf '%s\n' "fix: plain title" >"$work/msg"
if run_hook; then echo "ok: clean title passes"; else
	echo "FAIL: clean title rejected"
	cat "$work/out"
	status=1
fi

printf '%s\n' "feat: write as another character with /ai @Name#id" >"$work/msg"
if run_hook; then
	echo "FAIL: stray mention accepted"
	cat "$work/out"
	status=1
else echo "ok: stray mention rejected"; fi

printf '%s\n' "fix: thanks @alice" "" "Allow-mention: alice" >"$work/msg"
if run_hook; then echo "ok: allowed mention passes"; else
	echo "FAIL: allowed mention rejected"
	cat "$work/out"
	status=1
fi

exit "$status"
