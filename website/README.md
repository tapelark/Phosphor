# phosphor.online

The website of Phosphor. It is a [Plain CMS](https://github.com/plain-cms/plain) site: the words are files in this folder, `node build.js` turns them into pages, and Cloudflare Pages serves them.

## Edit

Open [phosphor.online/admin/](https://phosphor.online/admin/) and sign in with a GitHub token. Make a fine-grained one for this repository only, with "Contents: read and write" and "Actions: read", and let it expire. Publish saves the change to `main`, and the site shows it a minute or two later.

Everything the site says is in the lists on the left of the editor, in the order of the pages. You can also change the same files here, in `content/`. Three marks work in the texts:

- `{yearly-price}` and the other names in curly brackets are filled in from "App Store, prices, shared facts". Each field there says which name it fills in. They work in all texts except in that list itself.
- `|` starts a new line in headings and in the fields of the home and press pages, as in `Light on.|Ads off.` In the big box with the row of buttons above it, leave an empty line instead.
- Markdown: `**bold**` and `[words](/address/)`.

Buttons, menus, hints, messages, descriptions and the title in the browser tab take plain words only: a `|` or `**` would show up as it is.

Two things are not filled in and have to be changed by hand: the prices on the Terms page, which states them in its own words, and the days in "Home: the free week", if the number of free days changes.

Sign out when you are done. Until then the token stays in the browser, where every script on phosphor.online could read it. The only script from another company is the visitor counter's, and `themes/phosphor/templates/base.html` names it with a checksum, so browsers refuse it if it is ever changed.

## Preview

```bash
npm ci                    # once
node build.js --watch     # http://localhost:4000, builds again after every change
npm test                  # the tests, which also run before every deploy
```

## Release day

1. In the editor, open "App Store, prices, shared facts". Set "Is Phosphor in the App Store?" to "live", put the App Store address in the field below it, and publish. Every button and sentence changes with that, and the waiting list is gone from the home page. Without the address the site is not built, and the old one stays up.
2. Get that change on a Mac and run `sources/press/build.sh`. The press kit and the fact sheet are files, so they only change when they are built again. Commit what changed.
3. `sources/social/captions.md` says what to change in the pictures for social media.
4. The people on the waiting list still have to get the one e-mail we promised them, and then their addresses have to be deleted. Neither happens by itself: see the README of the private Worker. After that, shorten "The Waiting List" on the privacy page: only the addresses that bounced or reported us as spam are still kept, so the sentence about them and the address to write to have to stay.

## Waiting list

Until release the home page has a waiting list: people leave an e-mail address, confirm it with a code, and hear from us once, when Phosphor is out. Its words are in "Home page", under "The waiting list, until release"; the addresses go to a separate private Worker (`services.backend` in `site.config.json`), which sends the codes and keeps the list. The e-mail about the release is a step of its own, see "Release day".

## Press kit and pictures

`sources/press/build.sh` builds the press kit and the fact sheet from the same facts as the press page. Run it after changing those facts: the build of the site says when the kit is older. `sources/social/render.sh` draws the pictures for social media, the link preview and the logos. Both need a Mac with Google Chrome and say what else they need. Nothing in `sources/` is published.

## Deploy and update

`.github/workflows/deploy-website.yml` tests, builds and deploys the site when something in this folder changes on `main`. `.github/workflows/update-website-engine.yml` looks for a new version of Plain every Monday and opens a pull request. By hand it is `node tools/update.js <folder of Plain>`.

The comments `<!--email_off-->` around every page keep Cloudflare from hiding the e-mail addresses from people without scripts.

Two settings live in Cloudflare, under the domain phosphor.online, and not in this folder:

- Caching, Configuration, Browser Cache TTL: "Respect Existing Headers". With any other value browsers may keep an old press kit or picture for hours, whatever `static/_headers` says.
- Rules, Redirect Rules: www.phosphor.online goes to https://phosphor.online with the same path, status 301. `_redirects` can't do that, because it only knows paths.

## What is where

| Folder | What |
|---|---|
| `content/`, `data/` | The words, the menu, the line at the bottom, and the old addresses that lead to new ones |
| `media/` | Logos, screenshots and pictures |
| `static/` | Files that need a fixed address: icons, `og.png`, the press kit, and `_headers` for Cloudflare |
| `themes/phosphor/` | The look: page templates, styles, fonts, the scripts of the home page, and every drawing |
| `plugins/phosphor/` | Fills in the shared facts, checks the release switch, and gets the texts ready for the theme |
| `plugins/field-labels/` | Gives the fields in the editor readable names and help, from `site.config.json` |
| `sources/` | What the press kit and the pictures are made from |
| `tests/phosphor-site.test.js` | Our own tests |
| Everything in `engine.json` | Plain itself. Don't change it here: an update replaces it. |

A new font file needs a new name, because browsers keep fonts for a year.
