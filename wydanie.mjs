// Wydanie na GitHubie: wszystkie apki w jednym wydaniu (najpierw node zbuduj.mjs).
// Katalog Jajferkag wybiera paczke po nazwie (np. ^MikroNotatnik-.*-win\.zip$), wiec jedno wydanie obsluguje kazda apke.
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
const pkg = JSON.parse(fs.readFileSync('package.json', 'utf8'));
const v = pkg.version;
const REPO = 'Mikolajek6572/mikro-aplikacje';
const PRODUCTS = ['MikroNotatnik', 'MikroKalkulator', 'MikroStoper', 'MikroZadania'];
const files = PRODUCTS.flatMap((p) => [`dist/${p}-${v}-win.zip`, `dist/${p}-${v}-linux.tar.gz`, `dist/${p}-${v}-startax.tar.gz`])
  .concat(['MikroYouTube', 'MikroMultiScrEEns'].map((p) => `dist/${p}-${v}-startax.tar.gz`)) // tylko na tablet
  .concat([`dist/MikroMultiScrEEns-${v}-win.zip`]); // tylko Windows
for (const f of files) if (!fs.existsSync(f)) { console.error('Brak pliku ' + f + ' - najpierw node zbuduj.mjs'); process.exit(1); }
execFileSync('gh', ['release', 'create', `v${v}`, ...files, '--repo', REPO, '--title', `MikroAplikacje ${v}`, '--notes', process.argv[2] || `MikroAplikacje ${v}`], { stdio: 'inherit' });
