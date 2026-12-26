// texts.mjs — writes the texts of the press kit from the content of the site, for build.sh:
//   node texts.mjs <folder of the kit> <work folder>
// The kit gets README.txt and phosphor-words.txt, the work folder gets fact-sheet.html and kit-texts.json.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from '../../build.js';
import { render } from '../../lib/template.js';
import { fill } from '../../plugins/phosphor/words.js';
import { factSheet, kitTexts, statusOf, wordsFile } from '../../plugins/phosphor/kit.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const [kit, work] = process.argv.slice(2);
if (!work) throw new Error('usage: node texts.mjs <folder of the kit> <work folder>');

// The site publishes its content as JSON, with the shared facts filled in. That is what the kit reads.
const site = fs.mkdtempSync(path.join(os.tmpdir(), 'phosphor-site-'));
const { warn } = console;
let content;
try {
  console.warn = () => {}; // it would say that the kit is old, and that is being put right
  await build({ root, outDir: site, quiet: true });
  const read = (file) => JSON.parse(fs.readFileSync(path.join(site, 'api', `${file}.json`), 'utf8'));
  content = { press: read('pressPage/press'), pressWords: read('pressWords/index').items, pressFacts: read('pressFacts/index').items, facts: read('facts/phosphor') };
} finally {
  console.warn = warn;
  fs.rmSync(site, { recursive: true, force: true });
}

const { press, pressWords, pressFacts, facts } = content;
const read = (file) => fs.readFileSync(path.join(here, file), 'utf8');
fs.writeFileSync(path.join(kit, 'README.txt'), fill(read('README.txt'), { status: statusOf(facts), email: facts.email }, 'README.txt'));
fs.writeFileSync(path.join(kit, 'phosphor-words.txt'), wordsFile(pressWords));
fs.writeFileSync(path.join(work, 'fact-sheet.html'), render(read('fact-sheet.html'), { ...factSheet(press, pressFacts), email: facts.email, folder: pathToFileURL(`${root}/`).href }));
fs.writeFileSync(path.join(work, 'kit-texts.json'), kitTexts(content));
