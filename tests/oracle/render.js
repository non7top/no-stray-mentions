const { parseConventionalCommits } = require('release-please/build/src/commit');
const { DefaultChangelogNotes } = require('release-please/build/src/changelog-notes/default');

const sections = [
  { type: 'feat', section: 'Features' },
  { type: 'fix', section: 'Bug Fixes' },
  { type: 'perf', section: 'Performance Improvements' },
  { type: 'revert', section: 'Reverts' },
  { type: 'deps', section: 'Dependencies' },
];

// Which types show up in the notes is per-repo config, so the oracle can also run with all of them visible.
if (process.env.NSM_ALL_TYPES) {
  for (const type of ['docs', 'style', 'refactor', 'test', 'build', 'ci', 'chore', 'wip', 'Signed-off-by', 'Co-authored-by', 'Reviewed-by', 'Note', 'Release-As', 'FIX', 'Feat', 'Refs']) {
    sections.push({ type, section: type });
  }
}

const quiet = { warn() {}, error() {}, info() {}, debug() {}, trace() {} };

async function render(message) {
  const parsed = parseConventionalCommits([{ sha: 'abcdef1234567', message }], quiet);
  const notes = new DefaultChangelogNotes({ logger: quiet });
  return notes.buildNotes(parsed, {
    host: 'https://github.com',
    owner: 'o',
    repository: 'r',
    version: '1.0.0',
    previousTag: 'v0.9.0',
    currentTag: 'v1.0.0',
    targetBranch: 'master',
    changelogSections: sections,
  });
}

module.exports = { render };
