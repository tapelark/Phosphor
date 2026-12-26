// words.js — what a person can write in a text of this site, besides Markdown:
//   |                  starts a new line
//   {yearly-price}     is filled in from "App Store, prices, shared facts"
//   ## Name {#name}    gives a section of a page an address of its own
//   {who-knows-what}   alone on a line of a page: the drawing goes there

import { Marked } from 'marked';
import { renderMarkdown } from '../../lib/markdown.js';

const marked = new Marked({ gfm: true });
export const DRAWING = '{who-knows-what}';

/** Text of one line, with Markdown and "|" in it, as HTML without a paragraph around it. */
export const inline = (text) => marked.parseInline(String(text)).replace(/\|\s*/g, '<br>');

/** Fills in {tokens}. A name nobody knows stops the build: a visitor should never see curly brackets. */
export function fill(text, values, where) {
  return text.replace(/\{([a-z][a-z-]*)\}/g, (token, name) => {
    if (!(name in values)) throw new Error(`${where}: ${token} is not one of the shared facts. Use one of these: ${Object.keys(values).map((v) => `{${v}}`).join(' ')}`);
    return values[name];
  });
}

/** Paragraphs without the tags around them, if there is only one. */
export const unwrap = (html) => (html.match(/<p>/g)?.length === 1 ? html.trim().replace(/^<p>([\s\S]*)<\/p>$/, '$1') : html);

function section(source) {
  const [, first, rest] = source.match(/^## +(.*)\n?([\s\S]*)$/);
  const [, number, title, id] = first.trim().match(/^(?:(\d\d) )?(.*?)(?: *\{#([\w-]+)\})?$/);
  // The engine makes an id of every heading. Only the ones a person asked for are kept, so that no two are the same.
  return { number, id, heading: inline(title), html: renderMarkdown(rest).replace(/<(h[3-6]) id="[^"]*">/g, '<$1>') };
}

/** The lines above the first heading: a big first paragraph, and a list of links becomes the way into the page. */
function opening(source) {
  return renderMarkdown(source)
    .replace('<p>', '<p class="intro">')
    .replace(/<ul>(?=\s*(?:<li><a [^>]*>[^<]*<\/a><\/li>\s*)+<\/ul>)/, '<ul class="jump">');
}

/** A page's Markdown as [{ intro, sections, drawing }]: one part, or one more after each drawing. */
export function parts(body) {
  const pieces = body.split(/^\{who-knows-what\}[ \t]*$/m);
  return pieces.map((piece, i) => {
    const [before, ...rest] = piece.split(/^(?=## )/m);
    return { first: i === 0, intro: before.trim() ? opening(before) : '', sections: rest.map(section), drawing: i < pieces.length - 1 };
  });
}

/** The same Markdown without the marks only this site knows, for the search index and the API. */
export const plain = (body) => body.replaceAll(DRAWING, '').replace(/^(#+ .*?) *\{#[\w-]+\}[ \t]*$/gm, '$1');
