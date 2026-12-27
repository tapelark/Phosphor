// Phosphor's own tests, beside the engine's: the release switch, links and addresses, what a person may write in a text,
// and the names of fields in the editor. They read the real content, but build into a folder of their own.

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from '../build.js';
import { parseFrontmatter } from '../lib/content.js';
import { escapeHtml } from '../lib/util.js';
import { fill, inline, parts } from '../plugins/phosphor/words.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const work = path.join(root, 'tests/.tmp-phosphor');
const STORE = 'https://apps.apple.com/app/id1234567890';
const PAGES = ['index.html', '404.html', ...['how-it-works', 'support', 'about', 'privacy', 'terms', 'press'].map((name) => `${name}/index.html`)];

/** Builds a copy of the content after `change` had its way with the shared facts, or with another file of the content. */
async function site(name, change = (text) => text, file = 'facts/phosphor.md') {
  const from = path.join(work, name), dist = path.join(from, 'dist');
  fs.rmSync(from, { recursive: true, force: true });
  fs.mkdirSync(from, { recursive: true });
  fs.symlinkSync(path.join(root, 'plugins'), path.join(from, 'plugins')); // so that they find lib/ and the press kit
  // Copies, not links: the build would write through a link into the real folder.
  for (const part of ['admin', 'content', 'data', 'lib', 'media', 'themes/phosphor', 'config.defaults.json', 'site.config.json']) fs.cpSync(path.join(root, part), path.join(from, part), { recursive: true });
  const changed = path.join(from, 'content', file);
  fs.writeFileSync(changed, change(fs.readFileSync(changed, 'utf8')));
  await build({ root: from, outDir: dist, quiet: true });
  return { dist, page: (file) => fs.readFileSync(path.join(dist, file), 'utf8') };
}
const release = (state, address) => (text) => text.replace(/^appStoreUrl:.*\n/m, '')
  .replace(/^release: .*$/m, `release: ${state}${address ? `\nappStoreUrl: ${address}` : ''}`);
// What the buttons and sentences say is up to the content, so the tests read it there.
const words = Object.fromEntries(Object.entries(parseFrontmatter(fs.readFileSync(path.join(root, 'content/facts/phosphor.md'), 'utf8'), 'phosphor.md').data).map(([name, value]) => [name, escapeHtml(String(value))]));
const count = (text, part) => text.split(part).length - 1;

test.after(() => fs.rmSync(work, { recursive: true, force: true }));

test('until release every page says that it is not out yet, and nothing links to the App Store', async () => {
  const { page } = await site('soon', release('soon'));
  assert.equal(count(page('index.html'), `<span class="btn soon">${words.soonButton}</span>`), 2);
  assert.ok(page('press/index.html').includes(words.soonSentence));
  for (const file of PAGES) assert.doesNotMatch(page(file), /apps\.apple\.com|class="btn live"/, file);
});

test('one switch and one address change every place on release day', async () => {
  const { page } = await site('live', release('live', STORE));
  assert.equal(count(page('index.html'), `<a class="btn live" href="${STORE}">${words.liveButton}</a>`), 2);
  assert.ok(page('press/index.html').includes(words.liveSentence));
  assert.match(page('index.html'), new RegExp(`"installUrl": "${STORE}"`));
  for (const file of PAGES) for (const old of [words.soonButton, words.soonSentence, words.soonIts]) assert.ok(!page(file).includes(old), `${file} still says "${old}"`);
});

test('"live" without an App Store address stops the build and says why', async () => {
  await assert.rejects(site('no-address', release('live')), /App Store address/);
  await assert.rejects(site('wrong-address', release('live', 'https://example.com/phosphor')), /App Store address/);
});

test('every link and picture on the site leads somewhere, and the old addresses still do', async () => {
  const { dist, page } = await site('links');
  const idsOf = (html) => new Set([...html.matchAll(/ id="([^"]+)"/g)].map((m) => m[1]));
  for (const file of PAGES) {
    const html = page(file);
    const ids = [...html.matchAll(/ id="([^"]+)"/g)].map((m) => m[1]);
    assert.equal(ids.length, new Set(ids).size, `${file}: two parts have the same id`);
    for (const [, link] of html.matchAll(/ (?:href|src|srcset)="([^"]*)"/g)) {
      if (/^(https?:|mailto:|\/\/)/.test(link)) continue;
      const [address, anchor] = link.split('#');
      const where = address.split('?')[0];
      assert.ok(!where || where.startsWith('/'), `${file}: "${link}" should start with /`);
      const target = where ? path.join(dist, where.endsWith('/') ? `${where}index.html` : where) : path.join(dist, file);
      assert.ok(fs.existsSync(target), `${file}: "${link}" leads nowhere`);
      assert.doesNotMatch(where, /\.html$/, `${file}: "${link}" is an old address`);
      if (anchor) assert.ok(idsOf(fs.readFileSync(target, 'utf8')).has(anchor), `${file}: "${link}" names a part that is not there`);
    }
  }
  const redirects = fs.readFileSync(path.join(dist, '_redirects'), 'utf8');
  for (const name of ['how-it-works', 'support', 'privacy', 'terms', 'press']) assert.match(redirects, new RegExp(`^/${name}\\.html /${name}/ 301$`, 'm'));
  for (const file of ['favicon.ico', 'favicon.svg', 'apple-touch-icon.png', 'og.png', '_headers', 'assets/press/phosphor-press-kit.zip']) assert.ok(fs.existsSync(path.join(dist, file)), file);
  for (const file of ['CNAME', 'social.html', 'fact-sheet.html', 'sources']) assert.ok(!fs.existsSync(path.join(dist, file)), `${file} should not be published`);
});

test('the visitor counter is the only other site a page asks for anything', async () => {
  const { page } = await site('others');
  for (const file of PAGES) {
    const html = page(file);
    const asked = [...html.matchAll(/<(?:script|img|source|iframe)[^>]*? (?:src|srcset)=["']((?:https?:)?\/\/[^"']+)/g)].map((m) => m[1]);
    assert.deepEqual(asked, ['//gc.zgo.at/count.v5.js'], file);
    // The editor keeps a GitHub token on this address, so a script from elsewhere has to be the one we know.
    // Its address stands in single quotes, because the engine adds ?v= to addresses in double quotes that start with a slash.
    assert.match(html, /<script [^>]*src='\/\/gc\.zgo\.at\/count\.v5\.js' crossorigin="anonymous"\s+integrity="sha384-[\w+/]{64}">/, file);
    assert.doesNotMatch(html, /<link rel="(?:stylesheet|preload)" href="(?:https?:)?\/\//, file);
  }
});

test('every page credits Plain CMS, and none calls the code MIT or open source', async () => {
  const { page } = await site('credit');
  for (const file of PAGES) {
    const text = page(file);
    assert.match(text.slice(text.indexOf('<footer>')), /Built with <a href="https:\/\/github\.com\/plain-cms\/plain"[^>]*>Plain CMS<\/a>/, file);
    // "open-source" on the privacy page is about GoatCounter.
    assert.doesNotMatch(text, /MIT licen[cs]e|\bopen source\b/i, file);
  }
});

test('every page says who makes Phosphor, and the About page shows them', async () => {
  const { page } = await site('maker');
  for (const file of PAGES) assert.match(page(file).slice(page(file).indexOf('<footer>')), /Made by <a href="\/about\/">Victor Antofica<\/a>/, file);
  assert.match(page('about/index.html'), /<figure class="person">\s*<img src="\/media\/about\/[^"]+" width="\d+" height="\d+" alt="Victor Antofica">/);
  assert.match(page('index.html'), /"author": \{\s*"@type": "Person",[^}]*"name": "Victor Antofica"/);
  for (const file of PAGES) if (file !== 'about/index.html') assert.ok(!page(file).includes('class="person"'), file);
});

test('Cloudflare is told to leave the e-mail addresses alone on every page', async () => {
  // Without these comments it swaps each address for "[email protected]", which only turns back with scripts on.
  const { page } = await site('email');
  for (const file of PAGES) {
    const html = page(file), from = html.indexOf('<!--email_off-->'), to = html.indexOf('<!--/email_off-->');
    assert.ok(from > 0 && to > from, `${file} lacks the email_off comments`);
    const outside = html.slice(html.indexOf('<body'), from) + html.slice(to);
    assert.doesNotMatch(outside, /[\w.]+@[\w-]+\.\w/, file);
  }
});

test('an optional field that is cleared leaves no empty heading, paragraph or link behind', async () => {
  const { collections } = JSON.parse(fs.readFileSync(path.join(root, 'site.config.json'), 'utf8'));
  for (const [name, file, built] of [['home', 'home/index.md', 'index.html'], ['pressPage', 'press/press.md', 'press/index.html']]) {
    const optional = collections[name].fields.filter((field) => !field.required).map((field) => field.name);
    const { page } = await site(`cleared-${name}`, (text) => text.replace(new RegExp(`^(?:${optional.join('|')}):.*\\n`, 'gm'), ''), file);
    // A place for messages (role="status") is empty until there is one.
    const empty = [...page(built).matchAll(/<(a|p|h[1-6])\b(?![^>]*role="status")[^>]*>\s*<\/\1>/g)].map((m) => m[0]);
    assert.deepEqual(empty, [], built);
  }
});

test('texts: | starts a line, {names} are filled in, and a wrong name stops the build', async () => {
  assert.equal(inline('Light on.|Ads off.'), 'Light on.<br>Ads off.');
  assert.equal(inline('This space used |to be an ad.'), 'This space used <br>to be an ad.');
  assert.equal(inline('The **big** [facts](#facts) & more'), 'The <strong>big</strong> <a href="#facts">facts</a> &amp; more');
  assert.equal(fill('{yearly-price} a year', { 'yearly-price': '$12.99' }, 'x.md'), '$12.99 a year');
  assert.throws(() => fill('{yearly-prize}', { 'yearly-price': '$12.99' }, 'x.md'), /x\.md: \{yearly-prize\}/);
});

test('pages: headings make sections, with an address only where one is asked for', () => {
  const [first, second] = parts('Hello.\n\n- [One](#one)\n\n## One {#one}\n\nText.\n\n### Small\n\n## 02 Two\n\nMore.\n\n{who-knows-what}\n\n## Three\n\nEnd.\n');
  assert.match(first.intro, /<p class="intro">Hello\.<\/p>\s*<ul class="jump">/);
  assert.deepEqual(first.sections.map(({ id, number, heading }) => ({ id, number, heading })), [{ id: 'one', number: undefined, heading: 'One' }, { id: undefined, number: '02', heading: 'Two' }]);
  assert.match(first.sections[0].html, /<h3>Small<\/h3>/);
  assert.deepEqual([first.first, first.drawing, second.first, second.drawing, second.sections.length], [true, true, false, false, 1]);
});

test('the editor: every field has a name a person understands, and the engine still draws what field-labels renames', async () => {
  const { collections } = JSON.parse(fs.readFileSync(path.join(root, 'site.config.json'), 'utf8'));
  for (const [name, def] of Object.entries(collections)) {
    for (const field of def.fields) assert.ok(field.label, `${name}.${field.name} has no label in site.config.json`);
  }
  const { page } = await site('editor');
  assert.match(page('admin/index.html'), /plugins\/field-labels\/admin\.js/);
  const editor = fs.readFileSync(path.join(root, 'admin/js/editor.js'), 'utf8');
  for (const part of ["class: 'field'", "' (optional)'", "'Address (from the title)'", "class: 'editor-fields'", "class: 'more-fields'", "class: 'editor-split'", "class: 'editor-write'", "'Save draft'"]) {
    assert.ok(editor.includes(part), `admin/js/editor.js has changed (${part}): look at an entry in the editor and bring plugins/field-labels/admin.js up to date`);
  }
});
