// usage: node fuzz.js [count] [seed]
// Random commit messages go through release-please and through the check script.
// A mention that release-please links in the notes (outside a code span) and the
// script did not report is a failure. Extra reports are allowed: the script fails closed.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const { render } = require('./render.js');

const SCRIPT = process.env.NSM_SCRIPT || path.resolve(__dirname, '../../scripts/no-stray-mentions.sh');
const N = parseInt(process.argv[2] || '2000', 10);
let seed = parseInt(process.argv[3] || '1', 10);

function rnd() {
  seed = (seed * 1103515245 + 12345) & 0x7fffffff;
  return seed / 0x7fffffff;
}
const pick = (a) => a[Math.floor(rnd() * a.length)];
let counter = 0;

function mention() {
  const id = `u${++counter}`;
  return pick(['@' + id, '@' + id, '@' + id, '`@' + id + '`', '@types/' + id, 'a@' + id, '(@' + id + ')', '@' + id + '.', '@' + id + '#9']);
}
function maybe(text, p = 0.45) {
  return rnd() < p ? `${text} ${mention()}` : text;
}

const titles = [
  () => maybe('fix: t'),
  () => maybe('feat: t'),
  () => maybe('chore: t'),
  () => maybe('fix(scope): t'),
  () => maybe('feat!: t'),
  () => maybe('deps: bump x'),
  () => maybe('docs: t'),
  () => maybe('perf: t'),
  () => maybe('revert: t'),
  () => maybe('refactor: t'),
  () => maybe('not conventional'),
  () => 'Merge pull request #7 from o/b\n\n' + maybe(pick(['fix: t', 'feat: t', 'chore: t', 'plain'])),
];

const tokens = [
  'fix', 'feat', 'chore', 'deps', 'perf', 'revert', 'docs', 'FIX', 'Feat', 'fix(s)', 'feat(a-b)', 'fix!', 'feat(s)!',
  'Signed-off-by', 'Co-authored-by', 'Reviewed-by', 'Note', 'Release-As', 'Refs', 'BREAKING CHANGE', 'BREAKING-CHANGE', 'breaking change',
];

function footerLine() {
  const tok = pick(tokens);
  if (tok === 'Refs' && rnd() < 0.5) return maybe('Refs #12');
  return maybe(`${tok}: text`);
}

const bodyItems = [
  () => '',
  () => '',
  () => maybe('Some prose here.'),
  () => maybe('Another line of prose', 0.6),
  footerLine,
  footerLine,
  () => '  ' + footerLine(),
  () => maybe('- bullet item'),
  () => maybe('> quoted'),
  () => '---',
  () => 'BEGIN_NESTED_COMMIT',
  () => 'END_NESTED_COMMIT',
  () => maybe(pick(['fix: nested', 'feat(x): nested', 'chore: nested', 'deps: nested']), 0.7),
  () => maybe('see BREAKING-CHANGE: inline', 0.7),
  () => maybe('#### Deleted endpoints', 0.5),
  () => maybe('* starred item', 0.5),
  () => maybe(pick(['fix', 'feat', 'perf', 'docs', 'revert', 'test', 'wip']) + '(a): scoped entry', 0.7),
];

function gen() {
  const parts = [pick(titles)()];
  const k = Math.floor(rnd() * 7);
  for (let i = 0; i < k; i++) parts.push(pick(bodyItems)());
  return parts.join('\n') + '\n';
}

(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'oracle-'));
  const file = path.join(dir, 'msg');
  let missed = 0;
  let extra = 0;
  let agree = 0;
  const examples = [];
  for (let i = 0; i < N; i++) {
    const msg = gen();
    const notes = (await render(msg)).replace(/`[^`\n]*`/g, '');
    const leaked = new Set([...notes.matchAll(/\[@([A-Za-z0-9-]+)\]\(https:\/\/github\.com\/[A-Za-z0-9-]+\)/g)].map((m) => m[1]));
    fs.writeFileSync(file, msg);
    const r = spawnSync(SCRIPT, [file], { encoding: 'utf8' });
    if (r.status !== 0 && r.status !== 1) throw new Error(`script exit ${r.status}: ${r.stderr}`);
    const hits = new Set([...r.stderr.matchAll(/: @([A-Za-z0-9-]+) in /g)].map((m) => m[1]));
    const lost = [...leaked].filter((x) => !hits.has(x));
    if (lost.length) {
      missed++;
      if (examples.length < 10) examples.push({ msg, lost });
    } else if ([...hits].some((x) => !leaked.has(x))) {
      extra++;
    } else {
      agree++;
    }
  }
  fs.rmSync(dir, { recursive: true, force: true });
  console.log(JSON.stringify({ messages: N, agree, extraReports: extra, missedMentions: missed }));
  for (const e of examples) console.log('MISSED', JSON.stringify(e));
  process.exitCode = missed ? 1 : 0;
})();
