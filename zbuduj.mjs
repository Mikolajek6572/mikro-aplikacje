// Buduje kazda apke osobno: Windows ZIP, Linux tar.gz i paczke na tablet Startax (QML).
// node zbuduj.mjs [notatnik kalkulator ...]   (bez nazw - wszystkie)
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { build, Platform } from 'electron-builder';

const pkg = JSON.parse(fs.readFileSync('package.json', 'utf8'));
const v = pkg.version;
export const APPS = [
  { id: 'notatnik', product: 'MikroNotatnik', name: 'Notatnik', exe: 'mikro-notatnik' },
  { id: 'kalkulator', product: 'MikroKalkulator', name: 'Kalkulator', exe: 'mikro-kalkulator' },
  { id: 'stoper', product: 'MikroStoper', name: 'Stoper i minutnik', exe: 'mikro-stoper' },
  { id: 'zadania', product: 'MikroZadania', name: 'Lista zadan', exe: 'mikro-zadania' }
];
// tylko na tablet Startax (bez Electrona): gotowe pliki w startax/<id>
const TABLET_ONLY = [{ id: 'youtube', product: 'MikroYouTube' }, { id: 'multiscreens', product: 'MikroMultiScrEEns' }];
const only = process.argv.slice(2);
fs.mkdirSync('dist', { recursive: true });
for (const a of TABLET_ONLY.filter((x) => !only.length || only.includes(x.id))) {
  // klucz.js robi serwer na tablecie, a icon.ico jest tylko dla Windows
  execFileSync('tar', ['--owner=0', '--group=0', '--exclude=klucz.js', '--exclude=icon.ico', '--exclude=__pycache__', '-czf', `dist/${a.product}-${v}-startax.tar.gz`, '-C', path.join('startax', a.id), '.'], { stdio: 'inherit' });
}

for (const a of APPS.filter((x) => !only.length || only.includes(x.id))) {
  console.log(`\n=== ${a.product} ${v} ===`);
  // tablet Startax: QML + ikona + startax-app.json
  const st = path.join('startax', a.id);
  fs.writeFileSync(path.join(st, 'startax-app.json'), JSON.stringify({ id: a.id, name: a.name, main: 'main.qml', icon: 'icon.png' }) + '\n');
  fs.copyFileSync(path.join('apps', a.id, 'icon.png'), path.join(st, 'icon.png'));
  if (a.id === 'kalkulator') fs.copyFileSync('apps/kalkulator/licz.js', path.join(st, 'licz.js'));
  for (const f of fs.readdirSync('startax/wspolne')) fs.copyFileSync(path.join('startax/wspolne', f), path.join(st, f));
  execFileSync('tar', ['--owner=0', '--group=0', '-czf', `dist/${a.product}-${v}-startax.tar.gz`, '-C', st, '.'], { stdio: 'inherit' });
  // Windows i Linux: Electron z jedna apka w srodku
  await build({
    // Linux: sam folder, tar.gz robi WSL (szybciej niz 7za i z prawami do uruchamiania)
    targets: new Map([...Platform.WINDOWS.createTarget(['zip'], 1), ...Platform.LINUX.createTarget(['dir'], 1)]),
    config: {
      appId: `pl.mikrostudios.${a.id}`,
      productName: a.product,
      extraMetadata: { productName: a.product, mikroApp: a.id },
      directories: { output: `dist/build-${a.id}`, buildResources: `apps/${a.id}` },
      files: ['main.js', 'package.json', 'apps/wspolne.css', `apps/${a.id}/**`],
      win: { icon: `apps/${a.id}/icon.ico`, artifactName: `${a.product}-\${version}-win.zip` },
      linux: { icon: `apps/${a.id}/icon.png`, artifactName: `${a.product}-\${version}-linux.tar.gz`, category: 'Utility', executableName: a.exe }
    }
  });
  fs.copyFileSync(`dist/build-${a.id}/${a.product}-${v}-win.zip`, `dist/${a.product}-${v}-win.zip`);
  const top = `${a.product}-${v}`;
  execFileSync('wsl', ['-d', 'Debian', '--cd', process.cwd(), '--exec', 'bash', 'narzedzia/pakuj-linux.sh',
    `dist/build-${a.id}/linux-unpacked`, top, a.exe, 'dist'], { stdio: 'inherit' });
  fs.rmSync(`dist/build-${a.id}`, { recursive: true, force: true });
}
// tylko Windows (wlasny glowny proces i wirtualny monitor): MultiScrEEns - komputer jako nadajnik dla tabletu
const WINDOWS_ONLY = [{ id: 'multiscreens', product: 'MikroMultiScrEEns' }];
for (const a of WINDOWS_ONLY.filter((x) => !only.length || only.includes(x.id) || only.includes(x.id + '-win'))) {
  console.log(`\n=== ${a.product} ${v} (Windows) ===`);
  await build({
    targets: Platform.WINDOWS.createTarget(['zip'], 1),
    config: {
      appId: `pl.mikrostudios.${a.id}`,
      productName: a.product,
      extraMetadata: { productName: a.product, mikroApp: a.id },
      directories: { output: `dist/build-${a.id}`, buildResources: `apps/${a.id}` },
      files: ['main.js', 'package.json', `apps/${a.id}/**`],
      win: { icon: `apps/${a.id}/icon.ico`, artifactName: `${a.product}-\${version}-win.zip` }
    }
  });
  fs.copyFileSync(`dist/build-${a.id}/${a.product}-${v}-win.zip`, `dist/${a.product}-${v}-win.zip`);
  fs.rmSync(`dist/build-${a.id}`, { recursive: true, force: true });
}
console.log('\ngotowe:', fs.readdirSync('dist').filter((f) => f.includes(v)).join(', '));
