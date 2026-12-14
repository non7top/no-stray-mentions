#!/bin/sh
# Runs inside the oracle container: the repository is mounted read-only at /src.
set -eu

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

cp /src/tests/oracle/package.json /src/tests/oracle/package-lock.json /src/tests/oracle/*.js "$work/"
cd "$work"
npm ci --no-audit --no-fund --silent

export NSM_SCRIPT=/src/scripts/no-stray-mentions.sh
node fuzz.js 3000 1
NSM_ALL_TYPES=1 node fuzz.js 3000 2
