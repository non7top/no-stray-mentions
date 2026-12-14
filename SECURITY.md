# Security policy

Report vulnerabilities privately through GitHub's "Report a vulnerability" button on the repository's Security tab. Do not open a public issue for them.

Only the latest release receives fixes.

The script reads commit messages and prints findings to stderr. It makes no network calls and writes no files outside a temporary directory it removes on exit. The action runs the same scripts with the pull request title and the commit range passed through environment variables, never interpolated into shell text.
