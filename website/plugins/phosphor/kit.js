// kit.js — the texts of the press kit, from the content of the site. sources/press/build.sh puts them in the kit,
// and the build uses them to notice that the kit is older than the site.

import { inline, unwrap } from './words.js';
import { renderMarkdown } from '../../lib/markdown.js';

const text = (html) => html.replace(/<br>/g, ' ').replace(/<[^>]*>/g, '')
  .replace(/&(quot|#39|lt|gt|amp);/g, (m, name) => ({ quot: '"', '#39': "'", lt: '<', gt: '>', amp: '&' }[name]));

/** Markdown paragraphs as plain paragraphs. */
const paragraphs = (body) => renderMarkdown(body).trim().split(/\n+/).map(text);

/** phosphor-words.txt. Straight quotes, so that the file is plain ASCII and reads the same in every editor. */
export function wordsFile(pressWords) {
  return pressWords.map((entry) => {
    const all = paragraphs(entry.body);
    const have = all.join(' ').split(/\s+/).length;
    if (entry.count && have !== Number(entry.count)) throw new Error(`${entry.file}: "${entry.title}" should have ${entry.count} words, but it has ${have}`);
    return `${entry.title.toUpperCase()}\n\n${all.join('\n\n')}\n`;
  }).join('\n\n').replace(/[’‘]/g, "'").replace(/[“”]/g, '"').replace(/\u00a0/g, ' ');
}

/** What the template of the fact sheet needs. */
export function factSheet(press, pressFacts) {
  const facts = pressFacts.filter((fact) => fact.where !== 'page').map((fact) => ({
    title: fact.title, html: unwrap(renderMarkdown(fact.body)), more: fact.more && inline(fact.more), end: fact.sheetEnd && inline(fact.sheetEnd), big: fact.size === 'big',
  }));
  return {
    big: facts.filter((fact) => fact.big), facts: facts.filter((fact) => !fact.big),
    line: inline(press.sheetLine), what: inline(press.sheetText), caption: inline(press.sheetCaption), date: press.sheetDate,
  };
}

/** "Coming soon to the App Store." or what is said after release day. */
export const statusOf = (facts) => (facts.release === 'live' ? facts.liveSentence : facts.soonSentence);

/** Everything the kit says that comes from the site, in one string: if it changes, the kit is old. */
export const kitTexts = ({ press, pressWords, pressFacts, facts }) => JSON.stringify([
  pressWords.map((entry) => [entry.title, entry.body.trim()]), factSheet(press, pressFacts), statusOf(facts), facts.email,
], null, 1) + '\n';
