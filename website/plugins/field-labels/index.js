// field-labels — the editor names a field after its key ("Glancetext") and has no place for help. This plugin adds a
// script to the admin that reads more from site.config.json and changes what is on the screen, never what is saved.
// Without it the editor still works, with the plain names. It reads:
//   on a field:      label, help, group (a heading above this field), optionLabels (for a select)
//   on a collection: help, one ("question", for the "New question" button), single (true: one entry, that can't be added to),
//                    body (false: this collection has no main text; or { label, help })

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

export default {
  afterBuild(dist) {
    const page = path.join(dist, 'admin', 'index.html');
    if (!fs.existsSync(page)) return;
    fs.mkdirSync(path.join(dist, 'plugins/field-labels'), { recursive: true });
    for (const file of ['admin.js', 'admin.css']) fs.copyFileSync(path.join(here, file), path.join(dist, 'plugins/field-labels', file));
    const html = fs.readFileSync(page, 'utf8');
    fs.writeFileSync(page, html
      .replace('</head>', '<link rel="stylesheet" href="../plugins/field-labels/admin.css">\n</head>')
      .replace('</body>', '<script type="module" src="../plugins/field-labels/admin.js"></script>\n</body>'));
  },
};
