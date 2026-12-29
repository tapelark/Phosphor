// phosphor — gets the content ready for themes/phosphor. The theme only places words and drawings; what has to be
// worked out is worked out here, once per build, before the first page is drawn:
//   - {tokens} in every text, from content/facts/phosphor.md, and the release switch
//   - item.html.<field>: a text field with its Markdown and line breaks as HTML
//   - item.is.<option>: what a select field is set to, for {{#if}}
//   - data.show: the lists of the home and press pages, grouped the way the pages show them
//   - item.line: the main text without a paragraph around it
//   - page.parts: a Markdown page as sections
//   - data.facts.waitlist: where the waiting list sends its addresses, and nothing once Phosphor is out

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { escapeHtml } from '../../lib/util.js';
import { fill, inline, unwrap, parts, plain, DRAWING } from './words.js';
import { pictureSize } from './picture-size.js';
import { kitTexts, statusOf, wordsFile } from './kit.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const KIT = 'static/assets/press/phosphor-press-kit.zip';
const KIT_TEXTS = 'sources/press/kit-texts.json';
const prepared = new WeakSet();

/** Adds something for the templates that does not belong in the JSON API. */
const give = (item, name, value) => Object.defineProperty(item, name, { value, enumerable: false, configurable: true });

/** The entries the site can't do without. A draft counts as missing: better no new site than one without its home page. */
function only(collections, name, slug, def) {
  const entry = collections[name].find((item) => item.slug === slug);
  if (!entry) throw new Error(`${def.path}/${slug}.md is missing or a draft. The site needs it: publish it again`);
  return entry;
}

function sharedFacts(entry, services) {
  const live = entry.release === 'live';
  if (live && !/^https:\/\/apps\.apple\.com\/\S+$/.test(entry.appStoreUrl || '')) {
    throw new Error(`${entry.file}: Phosphor can't be "live" without its App Store address. Fill in appStoreUrl, it starts with https://apps.apple.com/`);
  }
  if (!live && !services.backend) throw new Error('site.config.json: "services.backend" is missing. Until release the waiting list on the home page sends its addresses there');
  const kit = path.join(root, KIT);
  if (!fs.existsSync(kit)) throw new Error(`${KIT} is missing. Build it with sources/press/build.sh`);
  return {
    ...entry, live,
    waitlist: live ? '' : `${services.backend}/waitlist`,
    status: statusOf(entry),
    itsStatus: live ? entry.liveIts : entry.soonIts,
    // A long address may break after the @, and only there.
    emailToBreak: escapeHtml(entry.email).replace('@', '@<wbr>'),
    kitSize: `${Math.round(fs.statSync(kit).size / 1e6)} MB`,
  };
}

const tokens = (facts) => ({
  status: facts.status, 'its-status': facts.itsStatus,
  'yearly-price': facts.yearlyPrice, 'monthly-price': facts.monthlyPrice, 'year-by-month': facts.yearByMonth, 'free-days': facts.freeDays,
  addresses: facts.addresses, email: facts.email, 'kit-size': facts.kitSize,
  // These are filled in later: by the scripts of the home page, by prepare(), and by parts().
  word: '{word}', time: '{time}', address: '{address}', 'who-knows-what': DRAWING,
});

/** What search engines read about the app. The prices are the ones on the page. */
function structuredData(home, facts, site, maker) {
  const url = `${site.url}/`;
  const offer = (name, price, per) => ({ '@type': 'Offer', name, price: price.replace(/[^\d.]/g, ''), priceCurrency: 'USD', description: `${facts.freeDays} days free, then ${price} ${per} until cancelled.` });
  return JSON.stringify({
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'WebSite', '@id': `${url}#site`, url, name: site.title, inLanguage: site.language },
      {
        '@type': 'MobileApplication', '@id': `${url}#app`, name: site.title, url, description: home.description, image: site.url + site.socialImage,
        operatingSystem: 'iOS 26 or later, iPadOS 26 or later', applicationCategory: 'UtilitiesApplication', isAccessibleForFree: false,
        softwareHelp: `${url}support/`, license: `https://github.com/${site.repo}/blob/main/LICENSE`,
        ...(maker ? { author: { '@type': 'Person', '@id': `${site.url}${maker.url}#person`, name: maker.person, url: site.url + maker.url, ...(maker.photo ? { image: site.url + maker.photo } : {}) } } : {}),
        ...(facts.live ? { installUrl: facts.appStoreUrl } : {}),
        offers: [offer('Yearly', facts.yearlyPrice, 'a year'), offer('Monthly', facts.monthlyPrice, 'a month')],
      },
    ],
  }, null, 1).replace(/</g, '\\u003c');
}

function measure(item, url) {
  if (!url?.startsWith('/')) throw new Error(`${item.file}: "${url}" is not a picture on this site. Its address starts with /media/`);
  try { return pictureSize(path.join(root, url)); }
  catch (error) { throw new Error(`${item.file}: can't use ${url} (${error.code === 'ENOENT' ? 'there is no such file' : error.message})`); }
}

function prepare(site) {
  const { collections, data, config } = site;
  const need = (name, slug) => only(collections, name, slug, config.collections[name]);
  const facts = sharedFacts(need('facts', 'phosphor'), config.services);
  const home = need('home', 'index');
  need('pressPage', 'press');
  const values = tokens(facts);

  for (const [name, def] of Object.entries(config.collections)) {
    // The engine sorts "order" as text, where 10 comes before 2.
    if (def.sortBy === 'order') collections[name].sort((a, b) => a.order - b.order);
    for (const item of collections[name]) {
      const html = {}, is = {};
      for (const field of def.fields) {
        const value = item[field.name];
        if (typeof value !== 'string') continue;
        if (field.type === 'select') is[value] = true;
        if (field.type !== 'text' && field.type !== 'textarea') continue;
        if (name !== 'facts') item[field.name] = fill(value, values, item.file);
        html[field.name] = inline(item[field.name]);
      }
      if (name !== 'facts') item.body = fill(item.body, values, item.file);
      give(item, 'html', html);
      give(item, 'is', is);
      give(item, 'look', { [def.template]: true });
      // The text without a paragraph around it, for places that already have one. item.content is filled in after this.
      Object.defineProperty(item, 'line', { get() { return unwrap(this.content || ''); }, enumerable: false });
      give(item, 'footer', collections.footerLinks.map((link) => ({ title: link.title, address: link.address, current: link.address === item.url })));
    }
  }

  for (const page of collections.pages) {
    give(page, 'parts', parts(page.body));
    if (page.photo) give(page, 'measure', measure(page, page.photo));
    page.body = plain(page.body);
  }
  give(home, 'structuredData', structuredData(home, facts, config.site, collections.pages.find((page) => page.slug === 'about' && page.person)));
  give(home, 'loudWord', home.makerWord.toUpperCase());
  if (!facts.live) {
    if (!home.html.waitSent?.includes('{address}')) throw new Error(`${home.file}: waitSent, the "Line when the code is sent", needs {address}. The visitor's address goes there`);
    home.html.waitSent = home.html.waitSent.replace('{address}', '<b id="wait-to"></b>'); // the script writes the address there
  }
  for (const logo of collections.logos) give(logo, 'measure', measure(logo, logo.image));
  for (const shot of collections.screenshots) give(shot, 'measure', measure(shot, shot.preview));
  for (const picture of collections.pictures) {
    const size = measure(picture, picture.image);
    give(picture, 'measure', { ...size, ratio: Number((size.width / size.height).toFixed(4)) });
  }

  const onPage = collections.pressFacts.filter((fact) => fact.where !== 'sheet');
  const { questions } = collections;
  const half = Math.ceil(questions.length / 2);
  questions.forEach((question, i) => give(question, 'first', i === 0));
  data.facts = facts;
  data.lost = need('notFound', 'page-not-found');
  // A link to a part of the home page is left out of the menu on a phone, where there is no room for it.
  for (const link of data.navigation || []) {
    link.label = fill(link.label, values, 'data/navigation.json');
    link.section = link.url.includes('#');
  }
  data.footerLinks = collections.footerLinks.map((link) => ({ title: link.title, address: link.address }));
  if (data.footer?.html) data.footer.html = fill(data.footer.html, values, 'data/footer.json').replace(/\|\s*/g, '<br>');
  data.show = {
    questions: [{ list: questions.slice(0, half) }, { list: questions.slice(half) }],
    bigFacts: onPage.filter((fact) => fact.is.big), facts: onPage.filter((fact) => !fact.is.big),
    dos: collections.logoRules.filter((rule) => rule.is.do), donts: collections.logoRules.filter((rule) => rule.is.dont),
    phones: collections.screenshots.filter((shot) => shot.is.iphone), pads: collections.screenshots.filter((shot) => shot.is.ipad),
  };
}

export default {
  transformContent(item, site) {
    if (!prepared.has(site)) { prepared.add(site); prepare(site); }
  },

  renderPage(page, html) {
    // On the home page itself, a link to one of its sections must not load the page again.
    if (page.url === '/') return html.replaceAll('href="/#', 'href="#');
  },

  afterBuild(dist, site) {
    fs.rmSync(path.join(dist, 'CNAME'), { force: true }); // for GitHub Pages; Cloudflare keeps the domain in its own settings

    // The editor's preview loads /plugins/<plugin>/client.css. Visitors never do.
    const assets = path.join(root, 'themes/phosphor/assets');
    const preview = fs.readFileSync(path.join(assets, 'tokens.css'), 'utf8').replaceAll('url("fonts/', 'url("/assets/fonts/') + fs.readFileSync(path.join(root, 'plugins/phosphor/preview.css'), 'utf8');
    fs.mkdirSync(path.join(dist, 'plugins/phosphor'), { recursive: true });
    fs.writeFileSync(path.join(dist, 'plugins/phosphor/client.css'), preview);

    const warn = (message) => console.warn(process.env.GITHUB_ACTIONS ? `::warning::${message}` : `  ⚠ ${message}`);
    const { pressPage, pressWords, pressFacts } = site.collections;
    try { wordsFile(pressWords); } catch (error) { warn(error.message); }
    const known = path.join(root, KIT_TEXTS);
    const now = kitTexts({ press: pressPage[0], pressWords, pressFacts, facts: site.data.facts });
    if (!fs.existsSync(known) || fs.readFileSync(known, 'utf8') !== now) warn('The press kit to download says something else than the press page. Build it again: website/sources/press/build.sh');
  },
};
