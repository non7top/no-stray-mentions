# no-stray-mentions

Fails when a commit message holds an `@login` mention that GitHub would list as a contributor on a release page.

GitHub builds the "Contributors" avatar list of a release from the `@mentions` in the release description. Tools such as release-please copy commit titles into that description, so a title like `feat: write as another character with /ai @Name#id` makes an unrelated account the only contributor of the release. Nothing else checks commit text for this.

It ships as one POSIX shell script with two entry points:

- a [pre-commit](https://pre-commit.com) hook that checks the message while you commit
- a GitHub Action that checks every commit of a pull request, and its title

Neither needs the GitHub API. Any stray mention fails; the account is never looked up.

## What is checked

Only the parts of a message that release-please can copy into release notes. The rules follow its commit parser:

- the commit title (the first line); for `Merge pull request #N from ...` also the first body line, which is the PR title
- every line that starts a new commit entry: a line after a blank line that begins with `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore` or `revert` (optional scope), then `: `
- the footer section: the trailing lines of the message that all look like `token: value` or `token #value`, with their indented continuation lines. release-please turns each footer such as `fix: also thanks @bob` or `deps: bump x` into its own entry. Any token counts, because which types show up depends on the project's changelog sections
- a `BREAKING CHANGE:` or `BREAKING-CHANGE:` note, from its line to the next blank line
- text between `BEGIN_NESTED_COMMIT` and `END_NESTED_COMMIT`, which is parsed as separate commits
- in the action, the pull request title

Ordinary body paragraphs are not scanned: they do not reach the notes. Real trailers such as `Signed-off-by: A B <a@example.com>` are footers and are scanned, and pass because the `@` of an address follows a word character.

This was checked against release-please 17.12.0 with a random-message oracle (`make oracle`, also run in CI): none of 6000 generated messages put a mention in the rendered notes that the script did not report. The script reports more than the oracle (for example mentions in titles with a type that the changelog hides), because it does not know your changelog sections. Not covered: a pull request body with a `BEGIN_COMMIT_OVERRIDE` block, which release-please uses instead of the commit messages.

A mention is an `@` that

- is at the start of the text or follows a character that is not a letter, digit or `_`, and
- is followed by one or more of `A-Z a-z 0-9 -`, and
- is not followed by `/` (so `@types/node` and `@biomejs/biome` stay plain text).

Text inside backtick code spans is ignored. `name@example.com` passes because the `@` follows a word character. Bot accounts such as `@dependabot` are real mentions and fail too.

Titles that fail:

```
feat: write as another character with /ai @Name#id
feat: thanks @alice
fix: ask @user.
fix: use `@alice here
```

Titles that pass:

```
fix: use `@alice` in the config
deps: bump @types/node from 22 to 24
deps: bump @biomejs/biome from 1 to 2
fix: contact name@example.com
```

Text is checked as bytes (`LC_ALL=C`), so a non-ASCII letter right before `@` counts as a non-word character and the mention fails.

## Allow-mention

A mention that is meant to be there is allowed per commit and per login with a trailer line in that commit:

```
feat: thanks @alice for the report

Allow-mention: alice
```

The trailer exempts only that login (case-insensitive) in that commit. It does not carry to other commits and there is no global allowlist. Give the login without `@`.

## pre-commit

```yaml
repos:
  - repo: https://github.com/non7top/no-stray-mentions
    rev: v1.0.0
    hooks:
      - id: no-stray-mentions
```

Install the commit-msg hook type once per clone:

```
pre-commit install --hook-type commit-msg
```

The hook runs at the `commit-msg` stage. It ignores the comment block and diff that git adds to the message file when it opens an editor, so those never trigger it.

## GitHub Action

```yaml
name: no-stray-mentions
on:
  pull_request:

permissions:
  contents: read

jobs:
  no-stray-mentions:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: non7top/no-stray-mentions@v1
```

Pin the action to a commit SHA if you pin your other actions.

The action needs full history (`fetch-depth: 0`) to list the commits. Without it the range cannot be resolved and the step fails instead of skipping.

| Input | Default | Meaning |
| --- | --- | --- |
| `base` | pull request base commit | exclusive start of the range `base..head` |
| `head` | pull request head commit | inclusive end of the range |
| `check-pr-title` | `true` | also check the pull request title |
| `pr-title` | title from the event | the title to check |

Outside `pull_request` events set `base` and `head` yourself.

Merge commits inside the range are checked like any other commit, because tools that read each commit of a merged branch (release-please does) read them too. The pull request title is checked as well: with the "merge commit" strategy GitHub puts it in the body of the commit it creates, and with squash merging it is normally the commit title.

Run it on `pull_request`, not `pull_request_target`.

## Run the script directly

```
scripts/no-stray-mentions.sh MESSAGE_FILE
```

Exit status 0 means clean, 1 means a stray mention was found, 2 means a usage or read error. `--label TEXT` changes the name shown in messages. `--strip-git-template` makes it skip git's own comment block and diff (the hook passes it).

`scripts/check-range.sh BASE HEAD [PR_TITLE]` is what the action runs.

## Development

Tests run in throwaway containers; nothing is installed on the host.

```
make test   # tests/run.sh under mawk (Debian) and busybox awk (Alpine)
make lint   # shellcheck
make hook   # the hook definition through pre-commit at the commit-msg stage
make oracle # compare with release-please's parser on random messages (needs network)
```

## License

MIT
