// Runs in the admin. Every screen is drawn at once by the engine; this renames what is in it, right after.

const app = document.getElementById('app');
let collections = {};
let busy = false, again = false;

const make = (tag, className, text) => Object.assign(document.createElement(tag), { className, textContent: text });
/** The engine's own name for a field, so that its row can be found. */
const engineName = (field) => field.name[0].toUpperCase() + field.name.slice(1);

function links() {
  for (const link of app.querySelectorAll('a[href^="#/new/"]')) {
    const def = collections[link.hash.slice('#/new/'.length)];
    if (!def) continue;
    if (def.single) link.remove();
    else if (def.one) link.textContent = link.textContent.replace(/^(New|Write the first) .*/, `$1 ${def.one}`);
  }
}

/** The list of a collection in the order of the site. The engine sorts it by date, and these have none. */
async function list(name) {
  const def = collections[name];
  const rows = app.querySelector('.rows');
  if (def.help) app.querySelector('.screen-head')?.after(make('p', 'fl-about', def.help));
  if (!rows || !def.sortBy) return;
  const { items } = await fetch(`../api/${name}/index.json`).then((r) => r.json());
  const place = (row) => { const at = items.findIndex((item) => row.hash.endsWith(`/${item.slug}`)); return at < 0 ? items.length : at; };
  rows.append(...[...rows.children].sort((a, b) => place(a) - place(b)));
}

function editor(name, isNew) {
  const def = collections[name];
  const screen = app.querySelector('.editor');
  const main = screen?.querySelector('.editor-fields');
  if (!main) return;
  if (def.help) screen.querySelector('.screen-head').after(make('p', 'fl-about', def.help));
  if (isNew && def.one) screen.querySelector('h1').textContent = `New ${def.one}`;

  const rows = new Map([...screen.querySelectorAll('label.field')].map((row) => [row.firstChild.data?.replace(/ \(optional\)$/, ''), row]));
  const address = rows.get('Address (from the title)');
  const grouped = def.fields.some((field) => field.group);
  def.fields.forEach((field, i) => {
    const row = rows.get(engineName(field));
    if (!row) return;
    const input = row.querySelector('input, select, textarea');
    if (field.label) row.firstChild.data = field.label + (field.required ? '' : ' (optional)');
    if (field.help) {
      const help = make('span', 'fl-help', field.help);
      help.id = `fl-${i}`;
      row.firstChild.after(help);
      // The help is read after the name, not as a part of it.
      input.setAttribute('aria-label', row.firstChild.data);
      input.setAttribute('aria-describedby', help.id);
    }
    for (const option of input.options || []) if (field.optionLabels?.[option.value]) option.textContent = field.optionLabels[option.value];
    if (field.type === 'text' || field.type === 'textarea') tidy(input);
    // The engine puts empty fields last. On a long form they belong where the page has them.
    if (grouped || row.parentElement === main) {
      if (field.group) main.insertBefore(make('h2', 'fl-group', field.group), address);
      main.insertBefore(row, address);
    }
  });
  main.classList.add('fl-form'); // one under the other: these are sentences more often than words
  const more = screen.querySelector('.more-fields');
  if (more && !more.querySelector('.field')) more.remove();

  // The address of an entry without a page of its own is just the name of its file. The one of a single entry must not change.
  if (def.single || !def.urlPattern) address.hidden = true;
  // A draft is taken off the site, and the site can't do without this one.
  if (def.single) for (const button of screen.querySelectorAll('.editor-actions button')) if (button.textContent === 'Save draft') button.hidden = true;

  const write = screen.querySelector('.editor-write');
  if (def.body === false) screen.querySelector('.editor-split').hidden = true;
  else if (def.body?.label && write) {
    const text = write.querySelector('.body-input');
    const title = make('h2', 'fl-group', def.body.label);
    title.id = 'fl-body';
    text.setAttribute('aria-labelledby', title.id);
    write.prepend(title, ...(def.body.help ? [make('p', 'fl-help', def.body.help)] : []));
  }
}

/** Two things the engine can't keep in these fields: a line break, and a straight quote at the very start. */
function tidy(input) {
  input.addEventListener('input', () => {
    const { value, selectionStart } = input;
    if (!/[\r\n]/.test(value)) return;
    input.value = value.replace(/[\r\n]/g, ' ');
    input.setSelectionRange(selectionStart, selectionStart);
  });
  input.addEventListener('change', () => { if (input.value.trim().startsWith('"')) input.value = input.value.replace(/"([^"]*)"/g, '“$1”').replace(/"/g, '”'); });
}

async function dress() {
  const [, screen, name] = location.hash.split('/');
  links();
  if (!collections[name] || app.querySelector('.fl-about, .fl-group')) return;
  if (screen === 'collection') await list(name);
  if (screen === 'edit' || screen === 'new') editor(name, screen === 'new');
}

async function run() {
  if (busy) { again = true; return; } // the screen changed while the last one was being dressed
  busy = true;
  do {
    again = false;
    try { await dress(); } catch (error) { console.warn('field-labels:', error); }
  } while (again);
  busy = false;
}

const { collections: found } = await fetch('../api/site.json').then((r) => r.json());
collections = found;
const observer = new MutationObserver(run);
observer.observe(app, { childList: true });
await run();
